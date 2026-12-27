import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:live_ffss_v2/core/errors/app_exception.dart';
import 'package:live_ffss_v2/core/providers.dart';
import 'package:live_ffss_v2/data/repositories/meeting_repository.dart';
import 'package:live_ffss_v2/data/repositories/result_repository.dart';
import 'package:live_ffss_v2/domain/heat.dart';
import 'package:live_ffss_v2/domain/heat_results.dart';
import 'package:live_ffss_v2/domain/lane_assignment.dart';
import 'package:live_ffss_v2/domain/live.dart';
import 'package:live_ffss_v2/domain/manual_timing.dart';
import 'package:live_ffss_v2/domain/meeting.dart';
import 'package:live_ffss_v2/domain/outbox.dart';
import 'package:live_ffss_v2/domain/race_result.dart';
import 'package:live_ffss_v2/features/auth/competition_roles.dart';
import 'package:live_ffss_v2/features/common/heat_results_reader.dart';
import 'package:live_ffss_v2/features/common/serial_refresh.dart';
import 'package:live_ffss_v2/features/officiel/outbox_service.dart';
import 'package:live_ffss_v2/features/programme/item_detail_refresh.dart';

part 'live_providers.freezed.dart';

/// L'API ne pousse rien : le programme et les places se relisent à ce
/// rythme, de quoi suivre les statuts des séries et leur composition.
const Duration liveRefresh = Duration(seconds: 60);

/// Les résultats des séries chaudes (`serie/:id`, une requête par série) se
/// relisent à ce rythme : le Live doit montrer un temps au plus vite
/// (décision du 2026-11-28).
const Duration liveFastRefresh = Duration(seconds: 20);

/// Une série dont tout est publié se relit encore à ce rythme : le juge
/// principal peut corriger une série validée.
const Duration liveSettledRefresh = Duration(minutes: 2);

/// L'onglet Live : le programme, les séries qui se courent, les dernières
/// courues, et les places de ces séries.
@freezed
abstract class LiveView with _$LiveView {
  const LiveView._();

  const factory LiveView({
    required List<Meeting> meetings,
    required List<LiveEntry> running,
    required List<LiveEntry> recent,

    /// Par id de place. Une valeur nulle est une place vide ; une clé absente,
    /// une place jamais lue.
    @Default(<int, LaneAssignment?>{}) Map<int, LaneAssignment?> lanes,

    /// Les résultats de chaque série (`serie/:id`), par id de course puis
    /// d'engagement : une saisie faite depuis l'app (chronos, DQ, forfait) se
    /// montre à tout le monde avant que le juge publie son temps.
    @Default(<int, Map<int, RaceResult>>{})
    Map<int, Map<int, RaceResult>> heatResults,

    /// Quand chaque série de [heatResults] a été lue (départ de la requête),
    /// par id de course : une saisie envoyée après n'y est pas encore.
    @Default(<int, DateTime>{}) Map<int, DateTime> resultsReadAt,

    /// Les saisies de ce téléphone pour la compétition, montrées avant que
    /// le site les publie.
    @Default(<OutboxOperation>[]) List<OutboxOperation> localOps,

    /// Les séries « En attente » qui se courent déjà (`hasStartEvidence`).
    @Default(<int>{}) Set<int> started,

    /// La dernière lecture réussie, affichée dans l'en-tête.
    DateTime? updatedAt,
  }) = _LiveView;

  /// Les places occupées de [heat], dans l'ordre des couloirs, complétées
  /// par les résultats de sa série et les saisies de ce téléphone.
  List<LaneAssignment> lanesOf(Heat heat) =>
      withHeatResults(lanesOfHeat(heat, lanes), _resultsOf(heat));

  /// Les places de [heat] telles que le site les publie, sans saisie locale :
  /// ce qui dit si la série a encore des résultats à venir.
  List<LaneAssignment> siteLanesOf(Heat heat) =>
      withHeatResults(lanesOfHeat(heat, lanes), heatResults[heat.id] ?? {});

  /// Le temps manuel des places de [heat] qui n'ont pas encore de temps du
  /// juge.
  Map<int, ManualTime> manualTimesOf(Heat heat) =>
      manualTimesOfLanes(lanesOf(heat), chronosOf(_resultsOf(heat)));

  /// Faux tant qu'aucune place de [heat] n'est lue : la carte ne doit pas
  /// encore annoncer une série sans résultat.
  bool lanesReadFor(Heat heat) => lanesRead(heat, lanes);

  /// Vrai pour une série « En attente » qui se court déjà.
  bool isStarted(Heat heat) => started.contains(heat.id);

  /// Les saisies de ce téléphone sur [heat] encore en file d'envoi.
  int sendingCount(Heat heat) => localOps
      .where(
        (op) => op.seriesId == heat.seriesId && op.state == OutboxState.pending,
      )
      .length;

  Map<int, RaceResult> _resultsOf(Heat heat) {
    final read = heatResults[heat.id] ?? const <int, RaceResult>{};
    final seriesId = heat.seriesId;
    if (seriesId == null || localOps.isEmpty) return read;
    return withLocalEntries(
      read,
      seriesId: seriesId,
      ops: localOps,
      readAt: resultsReadAt[heat.id],
    );
  }
}

/// Les saisies de ce téléphone pour une compétition.
List<OutboxOperation> _opsOf(List<OutboxOperation> queue, int competitionId) =>
    [
      for (final op in queue)
        if (op.competitionId == competitionId) op,
    ];

final liveProvider = AsyncNotifierProvider.autoDispose
    .family<LiveNotifier, LiveView, int>(LiveNotifier.new);

class LiveNotifier extends AsyncNotifier<LiveView>
    with SerialRefresh<LiveView> {
  LiveNotifier(this.competitionId);

  final int competitionId;

  /// Les séries à relire au prochain tour même hors course : celles qui
  /// étaient en cours à la dernière lecture (une fois terminées, leurs
  /// résultats finaux restent à lire, une dernière fois) et celles dont une
  /// place a échoué (sinon il leur manquerait un nageur jusqu'au
  /// rafraîchissement manuel).
  final Set<int> _readNextTick = {};

  /// Les séries « En attente » vues commencées : gardées d'une lecture du
  /// programme à l'autre, le statut du bureau ne bougeant pas.
  final Set<int> _started = {};

  DateTime _now() => ref.read(clockProvider)();

  @override
  Future<LiveView> build() async {
    _readNextTick.clear();
    _started.clear();
    final timer = Timer.periodic(liveRefresh, (_) => tick());
    final fast = Timer.periodic(liveFastRefresh, (_) => tickWith(_readHot));
    ref.onDispose(timer.cancel);
    ref.onDispose(fast.cancel);
    ref.listen(outboxProvider, _outboxChanged);
    // Lu avant toute attente : si la page se ferme pendant une requête,
    // `ref` ne peut plus servir.
    final runRef = ref;
    final repository = ref.read(meetingRepositoryProvider);
    final localOps = _opsOf(ref.read(outboxProvider), competitionId);

    final programme = await repository.getProgramme(competitionId);
    final selection = liveSelection(programme.meetings);
    // Page fermée pendant la lecture du programme : ses places ne seraient
    // montrées à personne.
    if (runRef.mounted) {
      _readNextTick.addAll([
        for (final entry in selection.running) entry.heat.id,
      ]);
      // Une centaine de places à lire : le Live s'affiche sans attendre.
      runInSeries(() => _readFirstLanes(runRef, repository, selection));
    }

    return LiveView(
      meetings: programme.meetings,
      running: selection.running,
      recent: selection.recent,
      localOps: localOps,
      updatedAt: _now(),
    );
  }

  /// La file d'envoi a changé : les saisies se montrent tout de suite, et une
  /// saisie qui vient de partir fait relire sa série sans attendre la boucle.
  void _outboxChanged(
    List<OutboxOperation>? previous,
    List<OutboxOperation> next,
  ) {
    final current = state.value;
    if (current == null) return;
    final ops = _opsOf(next, competitionId);
    state = AsyncData(current.copyWith(localOps: ops));
    final wasPending = {
      for (final op in previous ?? const <OutboxOperation>[])
        if (op.state == OutboxState.pending) op.id,
    };
    final sentSeries = {
      for (final op in ops)
        if (op.state == OutboxState.sent && wasPending.contains(op.id))
          op.seriesId,
    };
    if (sentSeries.isEmpty) return;
    final heats = [
      for (final heat in _shownHeats(current))
        if (sentSeries.contains(heat.seriesId)) heat,
    ];
    if (heats.isEmpty) return;
    final runRef = ref;
    runInSeries(() => _readHeatResults(runRef, heats));
  }

  /// Les places du premier affichage : d'abord celles des séries en cours,
  /// que le spectateur est venu voir, puis celles des dernières séries.
  Future<void> _readFirstLanes(
    Ref runRef,
    MeetingRepository repository,
    ({List<LiveEntry> running, List<LiveEntry> recent}) selection,
  ) async {
    // La vue n'est installée qu'après le retour de `build` : écrire avant
    // serait écrasé par elle.
    await Future<void>.microtask(() {});
    if (!runRef.mounted) return;
    try {
      await future;
    } on AppException {
      return;
    }
    for (final batch in [selection.running, selection.recent]) {
      // Une construction remplacée (page fermée, ou `invalidateSelf`) ne doit
      // ni lire pour personne ni écrire dans le registre de celle qui l'a
      // remplacée.
      if (!runRef.mounted) return;
      final heats = [for (final entry in batch) entry.heat];
      await _readLanes(runRef, repository, heats);
      if (!runRef.mounted) return;
      await _readHeatResults(runRef, heats);
    }
  }

  /// Les places de [heats], ajoutées à celles déjà lues.
  Future<void> _readLanes(
    Ref runRef,
    MeetingRepository repository,
    List<Heat> heats,
  ) async {
    final placeIds = _placeIds(heats);
    if (placeIds.isEmpty) return;
    final fetched = await repository.getLanes(placeIds);
    if (!runRef.mounted) return;
    final current = state.value;
    if (current == null) return;
    _readNextTick.addAll(_incomplete(heats, fetched));
    state = AsyncData(
      current.copyWith(lanes: mergeLanes(current.lanes, fetched, placeIds)),
    );
  }

  /// Les résultats des séries [heats], ajoutés à ceux déjà lus : une série en
  /// échec garde ce qu'elle montrait. Rend ceux qui ont été lus.
  Future<Map<int, Map<int, RaceResult>>> _readHeatResults(
    Ref runRef,
    List<Heat> heats,
  ) async {
    // L'heure du départ : une saisie envoyée pendant la requête peut lui
    // manquer, elle reste donc montrée depuis la file.
    final readAt = _now();
    final read = await readHeatResults(
      runRef.read(resultRepositoryProvider),
      heats,
      alive: () => runRef.mounted,
    );
    if (!runRef.mounted || read.isEmpty) return read;
    final current = state.value;
    if (current == null) return read;
    state = AsyncData(
      current.copyWith(
        heatResults: {...current.heatResults, ...read},
        resultsReadAt: {
          ...current.resultsReadAt,
          for (final id in read.keys) id: readAt,
        },
        updatedAt: _now(),
      ),
    );
    return read;
  }

  /// La boucle rapide : les résultats des séries chaudes (en cours, ou
  /// courues dont une place attend encore son issue), de celles dont tout est
  /// publié une fois toutes les [liveSettledRefresh], et des séries « En
  /// attente » qui suivent la dernière commencée. Une de celles-ci où un
  /// résultat paraît passe en cours. [also] : d'autres séries à lire dans la
  /// même passe (celles que la relecture du programme vient de relire).
  Future<void> _readHot({List<Heat> also = const []}) async {
    final current = state.value;
    if (current == null) return;
    final runRef = ref;
    final now = _now();
    final candidates = [
      for (final entry in startCandidates(current.meetings, _started))
        entry.heat,
    ];
    final running = {for (final entry in current.running) entry.heat.id};
    final alsoIds = {for (final heat in also) heat.id};
    final hot = [
      for (final heat in _shownHeats(current))
        if (alsoIds.contains(heat.id) ||
            running.contains(heat.id) ||
            !isHeatSettled(current.siteLanesOf(heat)) ||
            _readBefore(current, heat, now.subtract(liveSettledRefresh)))
          heat,
      ...candidates,
    ];
    if (hot.isEmpty) return;
    final read = await _readHeatResults(runRef, hot);
    if (!runRef.mounted) return;
    final begun = [
      for (final heat in candidates)
        if (hasStartEvidence(read[heat.id] ?? const {})) heat,
    ];
    if (begun.isEmpty) return;
    _started.addAll([for (final heat in begun) heat.id]);
    _readNextTick.addAll([for (final heat in begun) heat.id]);
    final view = state.value;
    if (view == null) return;
    final selection = liveSelection(view.meetings, started: _started);
    state = AsyncData(
      view.copyWith(
        running: selection.running,
        recent: selection.recent,
        started: {..._started},
      ),
    );
    await _readLanes(runRef, runRef.read(meetingRepositoryProvider), begun);
  }

  bool _readBefore(LiveView view, Heat heat, DateTime limit) {
    final readAt = view.resultsReadAt[heat.id];
    return readAt == null || !readAt.isAfter(limit);
  }

  @override
  void beforeManualRefresh() => retryFailedRoles(ref, competitionId);

  /// Relit le programme et toutes les places, validées comprises : le juge
  /// principal peut encore corriger une série validée.
  @override
  Future<void> reloadAll() => _reload(everything: true);

  /// Le programme, puis les places des seules séries qui peuvent avoir
  /// changé : les autres (dernières courues, validées ou non) attendent le
  /// rafraîchissement manuel, décision du 2026-10-18 qui épargne une centaine
  /// de requêtes par minute. Leurs résultats suivent par la boucle rapide.
  @override
  Future<void> reloadIncremental() => _reload(everything: false);

  Future<void> _reload({required bool everything}) async {
    final current = state.value;
    if (current == null) return;
    // Cette lecture peut survivre à la page : seul le `Ref` de son départ dit
    // si son résultat compte encore.
    final runRef = ref;
    final repository = ref.read(meetingRepositoryProvider);
    try {
      final programme = await repository.getProgramme(competitionId);
      if (!runRef.mounted) return;
      final selection = liveSelection(programme.meetings, started: _started);
      final selected = _heats(selection);
      final running = {for (final entry in selection.running) entry.heat.id};
      // Une série sans aucune place lue (nouvelle venue, ou tout en échec)
      // laisserait sa carte en chargement.
      final due = [
        for (final heat in selected)
          if (everything ||
              running.contains(heat.id) ||
              _readNextTick.contains(heat.id) ||
              !lanesRead(heat, current.lanes))
            heat,
      ];
      final placeIds = _placeIds(due);
      final fetched = placeIds.isEmpty
          ? const <int, LaneAssignment?>{}
          : await repository.getLanes(placeIds);
      if (!runRef.mounted) return;
      _readNextTick
        ..clear()
        ..addAll(running)
        ..addAll(_incomplete(due, fetched));
      // Les places des séries sorties du Live ne servent plus.
      final kept = {for (final heat in selected) ...heat.placeIds};
      final merged = mergeLanes(current.lanes, fetched, placeIds)
        ..removeWhere((id, _) => !kept.contains(id));
      final shown = {for (final heat in selected) heat.id};
      // L'état a pu bouger pendant la lecture (file d'envoi, boucle rapide).
      final latest = state.value ?? current;
      state = AsyncData(
        latest.copyWith(
          meetings: programme.meetings,
          running: selection.running,
          recent: selection.recent,
          lanes: merged,
          heatResults: {
            for (final MapEntry(:key, :value) in latest.heatResults.entries)
              if (shown.contains(key)) key: value,
          },
          started: {..._started},
          updatedAt: _now(),
        ),
      );
      // La boucle rapide est sautée pendant cette relecture : elle passe ici.
      await _readHot(also: due);
    } on AppException catch (error, stackTrace) {
      if (!runRef.mounted) return;
      state = AsyncError(error, stackTrace);
    }
  }

  List<Heat> _heats(({List<LiveEntry> running, List<LiveEntry> recent}) s) => [
    for (final entry in [...s.running, ...s.recent]) entry.heat,
  ];

  List<Heat> _shownHeats(LiveView view) => [
    for (final entry in [...view.running, ...view.recent]) entry.heat,
  ];

  /// Une course sans série (finale pas encore générée) n'est pas affichée :
  /// lire ses places ne servirait à rien.
  List<int> _placeIds(Iterable<Heat> heats) => [
    for (final heat in heats)
      if (heat.seriesId != null) ...heat.placeIds,
  ];

  /// Les séries de [heats] dont une place manque à [fetched].
  Iterable<int> _incomplete(
    Iterable<Heat> heats,
    Map<int, LaneAssignment?> fetched,
  ) => [
    for (final heat in heats)
      if (heat.seriesId != null && !heat.placeIds.every(fetched.containsKey))
        heat.id,
  ];
}
