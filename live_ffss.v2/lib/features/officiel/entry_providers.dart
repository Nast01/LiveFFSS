import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:live_ffss_v2/core/errors/app_exception.dart';
import 'package:live_ffss_v2/core/providers.dart';
import 'package:live_ffss_v2/core/storage/write_queue.dart';
import 'package:live_ffss_v2/data/repositories/meeting_repository.dart';
import 'package:live_ffss_v2/data/repositories/result_repository.dart';
import 'package:live_ffss_v2/domain/account.dart';
import 'package:live_ffss_v2/domain/heat.dart';
import 'package:live_ffss_v2/domain/lane_assignment.dart';
import 'package:live_ffss_v2/domain/manual_timing.dart';
import 'package:live_ffss_v2/domain/programme.dart';
import 'package:live_ffss_v2/domain/race_result.dart';
import 'package:live_ffss_v2/features/auth/competition_roles.dart';
import 'package:live_ffss_v2/features/auth/session.dart';
import 'package:live_ffss_v2/features/common/serial_refresh.dart';
import 'package:live_ffss_v2/features/officiel/entry_view.dart';
import 'package:live_ffss_v2/features/officiel/outbox_service.dart';
import 'package:live_ffss_v2/features/programme/item_detail_refresh.dart';
import 'package:live_ffss_v2/features/programme/programme_providers.dart';

part 'entry_providers.freezed.dart';

/// L'écran de saisie relit sa série à ce rythme : un `temps` posé par le juge
/// la passe en lecture seule.
const Duration entryRefresh = Duration(seconds: 30);

/// L'écran de saisie ouvert depuis un créneau, sur une série s'il y en a une.
typedef EntryKey = ({int competitionId, int itemId, int? heatId});

typedef EntryHeatKey = ({int competitionId, int heatId});

enum EntryAccess {
  checking,
  allowed,

  /// Les rôles n'ont pas pu être lus pour la session en cours : ni permis ni
  /// refusé, l'écran propose de réessayer.
  unverified,
  denied,
}

/// La saisie ne s'ouvre qu'aux rôles qui le permettent, établis pour la
/// session en cours ; pendant leur première lecture, l'écran attend.
final entryAccessProvider = Provider.autoDispose.family<EntryAccess, int>((
  ref,
  competitionId,
) {
  final roles = ref.watch(competitionRolesProvider(competitionId));
  final connected = ref.watch(sessionProvider).value != null;
  if (roles.isLoading) {
    // Une relecture garde le dernier droit établi : passer par l'attente
    // fermerait l'écran, et les chiffres tapés avec lui. Un refus, lui, n'est
    // pas établi pour la session qui vient de s'ouvrir.
    return roles.hasValue && canEnterResults(roles.value!.roles)
        ? EntryAccess.allowed
        : EntryAccess.checking;
  }
  // Sans session, il n'y avait rien à vérifier.
  if (roles.hasError) {
    return connected ? EntryAccess.unverified : EntryAccess.denied;
  }
  return canEnterResults(roles.value?.roles ?? const [])
      ? EntryAccess.allowed
      : EntryAccess.denied;
});

/// L'écran de saisie face à la session : [owner] est le compte sous lequel il
/// a été ouvert ; [frozen], l'écran reste monté mais rien ne s'y saisit.
typedef EntryGate = ({EntryAccess access, bool frozen, String? owner});

/// Une session fermée pendant la saisie (expiration, déconnexion) gèle
/// l'écran au lieu de le fermer : les chiffres tapés et la série atteinte
/// attendent la reconnexion du même compte, pendant laquelle les droits se
/// relisent. Un autre compte ne reprend rien de l'écran du précédent.
EntryGate entryGate({
  required EntryAccess access,
  required String? account,
  required String? owner,
}) {
  final String? kept =
      account != null && owner != null && !isSameAccount(account, owner)
      ? null
      : owner;
  if (account == null) {
    // Les rôles de la session close peuvent encore se relire : sans
    // session, rien n'est permis.
    final shown = access == EntryAccess.allowed ? EntryAccess.checking : access;
    return (access: shown, frozen: kept != null, owner: kept);
  }
  if (access == EntryAccess.allowed) {
    return (access: access, frozen: false, owner: account);
  }
  // Même compte, droit refusé pour de bon : l'écran se ferme.
  if (kept == null || access == EntryAccess.denied) {
    return (access: access, frozen: false, owner: null);
  }
  return (access: access, frozen: true, owner: kept);
}

class EntryGateNotifier extends Notifier<EntryGate> {
  EntryGateNotifier(this.competitionId);

  final int competitionId;

  // Dans un champ : chaque changement de session ou de droit reconstruit ce
  // notifier, qui doit se souvenir du compte de l'écran.
  String? _owner;

  @override
  EntryGate build() {
    final gate = entryGate(
      access: ref.watch(entryAccessProvider(competitionId)),
      account: ref.watch(sessionProvider).value?.label,
      owner: _owner,
    );
    _owner = gate.owner;
    return gate;
  }
}

final entryGateProvider = NotifierProvider.autoDispose
    .family<EntryGateNotifier, EntryGate, int>(EntryGateNotifier.new);

/// La clé des fournisseurs de l'écran ([current]) tient tant qu'il est
/// montré, ses chiffres tapés en dépendent ; remonté, il repart de la série
/// de l'adresse ([fromRoute]), que la navigation ‹ › tient à jour.
EntryKey? entryScreenKey(
  EntryGate gate,
  EntryKey? current,
  EntryKey fromRoute,
) => gate.frozen || gate.access == EntryAccess.allowed
    ? current ?? fromRoute
    : null;

/// Le couloir suivi (nul : « Tous »), gardé sur l'appareil par compétition :
/// un officiel tient le même couloir toute la réunion, d'une série et d'un
/// lancement à l'autre.
class EntryLaneFilterNotifier extends AsyncNotifier<int?> {
  EntryLaneFilterNotifier(this.competitionId);

  final int competitionId;

  static String storageKey(int competitionId) =>
      'entry_lane_filter_$competitionId';

  final _writes = WriteQueue();

  /// Se termine quand les écritures déjà demandées sont finies.
  Future<void> get writesDone => _writes.idle;

  /// Une valeur illisible vaut « Tous ».
  @override
  Future<int?> build() async => int.tryParse(
    await ref.watch(localStoreProvider).read(storageKey(competitionId)) ?? '',
  );

  Future<void> select(int? lane) async {
    state = AsyncData(lane);
    final store = ref.read(localStoreProvider);
    final key = storageKey(competitionId);
    await _writes.run(() async {
      try {
        await (lane == null ? store.delete(key) : store.write(key, '$lane'));
      } on AppException {
        // Le choix vaut pour cette fois ; il sera seulement oublié au
        // prochain lancement.
      }
    });
  }
}

final entryLaneFilterProvider = AsyncNotifierProvider.autoDispose
    .family<EntryLaneFilterNotifier, int?, int>(EntryLaneFilterNotifier.new);

/// La série ouverte et ses voisines, d'après le programme (relu toutes les
/// 30 s, sans perdre la série choisie).
class EntryNavigator extends Notifier<AsyncValue<EntryCursor?>> {
  EntryNavigator(this.key);

  final EntryKey key;

  // Dans un champ, pas seulement dans `state` : chaque relecture du
  // programme reconstruit ce notifier.
  int? _heatId;

  @override
  AsyncValue<EntryCursor?> build() =>
      _cursor(ref.watch(programmeProvider(key.competitionId)));

  AsyncValue<EntryCursor?> _cursor(AsyncValue<Programme> programme) =>
      programme.whenData(
        (p) => entryCursor(
          p.meetings,
          itemId: key.itemId,
          heatId: _heatId ?? key.heatId,
        ),
      );

  /// Faux s'il n'y a pas de série avant.
  bool previous() => _moveTo(state.value?.previous?.heat.id);

  /// Faux s'il n'y a pas de série après.
  bool next() => _moveTo(state.value?.next?.heat.id);

  bool _moveTo(int? heatId) {
    if (heatId == null) return false;
    _heatId = heatId;
    state = _cursor(ref.read(programmeProvider(key.competitionId)));
    return true;
  }
}

final entryNavigatorProvider = NotifierProvider.autoDispose
    .family<EntryNavigator, AsyncValue<EntryCursor?>, EntryKey>(
      EntryNavigator.new,
    );

/// Une série lue pour la saisie : ses places et ses résultats.
@freezed
abstract class EntryHeatData with _$EntryHeatData {
  const EntryHeatData._();

  const factory EntryHeatData({
    required Heat heat,

    /// Par id de place, comme dans le détail d'un créneau.
    @Default(<int, LaneAssignment?>{}) Map<int, LaneAssignment?> lanes,

    /// Par id d'engagement.
    @Default(<int, RaceResult>{}) Map<int, RaceResult> results,

    /// Quand la lecture a commencé : une saisie envoyée depuis n'y est pas.
    required DateTime readAt,
  }) = _EntryHeatData;

  List<LaneAssignment> get occupied => lanesOfHeat(heat, lanes);
}

class EntryHeatNotifier extends AsyncNotifier<EntryHeatData>
    with SerialRefresh<EntryHeatData> {
  EntryHeatNotifier(this.key);

  final EntryHeatKey key;

  @override
  Future<EntryHeatData> build() async {
    final timer = Timer.periodic(entryRefresh, (_) => tick());
    ref.onDispose(timer.cancel);
    final competitionId = key.competitionId;
    // Le navigateur l'écoute déjà ; l'écoute à vide le garde en vie si la
    // série est lue avant lui.
    ref.listen(programmeProvider(competitionId), (_, _) {});
    // Lus avant toute attente : si l'écran se ferme pendant une requête,
    // `ref` ne peut plus servir.
    final read = _reader();
    final Programme programme =
        ref.read(programmeProvider(competitionId)).value ??
        await ref.read(programmeProvider(competitionId).future);
    final heat = _findHeat(programme);
    if (heat == null) throw NotFoundException('heat ${key.heatId}');
    return read(heat, const {});
  }

  @override
  Future<void> reloadAll() => _reload();

  @override
  Future<void> reloadIncremental() => _reload();

  @override
  void beforeManualRefresh() => retryFailedRoles(ref, key.competitionId);

  @override
  void beforeReloadFromScratch() {
    final programme = ref.read(programmeProvider(key.competitionId));
    if (programme.hasError || !programme.hasValue) {
      ref.invalidate(programmeProvider(key.competitionId));
    }
  }

  Future<void> _reload() async {
    final current = state.value;
    if (current == null) return;
    final runRef = ref;
    final programme = ref.read(programmeProvider(key.competitionId)).value;
    // Les places d'une série peuvent changer quand le bureau la recompose.
    final heat =
        (programme == null ? null : _findHeat(programme)) ?? current.heat;
    try {
      final next = await _reader()(heat, current.lanes);
      if (!runRef.mounted) return;
      state = AsyncData(next);
    } on AppException catch (error, stackTrace) {
      if (!runRef.mounted) return;
      state = AsyncError(error, stackTrace);
    }
  }

  Heat? _findHeat(Programme programme) {
    for (final meeting in programme.meetings) {
      for (final item in meeting.items) {
        for (final heat in item.heats) {
          if (heat.id == key.heatId && canEnterHeat(heat)) return heat;
        }
      }
    }
    return null;
  }

  /// La lecture d'une série, avec ce qu'elle prend de `ref` pris tout de
  /// suite.
  Future<EntryHeatData> Function(Heat, Map<int, LaneAssignment?>) _reader() {
    final clock = ref.read(clockProvider);
    final meetings = ref.read(meetingRepositoryProvider);
    final results = ref.read(resultRepositoryProvider);
    return (heat, previous) async {
      final readAt = clock();
      // Ensemble : la saisie attend les deux.
      final pendingLanes = meetings.getLanes(heat.placeIds);
      final Map<int, RaceResult> read;
      try {
        read = await results.getHeatResults(heat.seriesId!);
      } on AppException {
        pendingLanes.ignore();
        rethrow;
      }
      final lanes = await pendingLanes;
      return EntryHeatData(
        heat: heat,
        lanes: mergeLanes(previous, lanes, heat.placeIds),
        results: read,
        readAt: readAt,
      );
    };
  }
}

final entryHeatProvider = AsyncNotifierProvider.autoDispose
    .family<EntryHeatNotifier, EntryHeatData, EntryHeatKey>(
      EntryHeatNotifier.new,
    );

/// Les couloirs de la série, avec les saisies du compte connecté par-dessus.
final entryLanesProvider = Provider.autoDispose
    .family<AsyncValue<List<EntryLane>>, EntryHeatKey>((ref, key) {
      final data = ref.watch(entryHeatProvider(key));
      final queue = ref.watch(outboxProvider);
      final account = ref.watch(sessionProvider).value?.label;
      return data.whenData(
        (d) => entryLanes(
          heat: d.heat,
          lanes: d.occupied,
          results: d.results,
          queue: queue,
          account: account,
          readAt: d.readAt,
        ),
      );
    });

/// Ce que l'écran de saisie a de propre à l'officiel : le couloir ouvert
/// depuis la liste, les chiffres tapés et pas encore enregistrés, le champ
/// actif du pavé.
@freezed
abstract class EntryEditorState with _$EntryEditorState {
  const factory EntryEditorState({
    int? openPlaceId,

    /// Par id de place : les trois champs, en chiffres tapés au pavé.
    @Default(<int, List<String>>{}) Map<int, List<String>> drafts,
    @Default(0) int field,

    /// Le champ vient d'être choisi : le prochain chiffre le remplace.
    @Default(true) bool replaceNext,
  }) = _EntryEditorState;
}

enum EntrySaveOutcome {
  /// En file : partira dès que possible.
  saved,

  /// Rien de changé : rien à mettre en file.
  unchanged,

  /// En file, mais pas enregistrée sur l'appareil : elle ne tient qu'en
  /// mémoire, et l'écran doit le dire.
  notPersisted,

  /// Un chrono invalide : rien ne part.
  invalid,

  /// Une DQ sans code : rien ne part.
  missingCode,

  /// Personne n'est connecté : rien ne part.
  notConnected,

  /// Validé par le juge, ou sans engagement : rien ne part.
  readOnly,

  /// Couloir forfait : des chiffres tapés avant le forfait ne partent pas.
  forfeit,
}

/// Une saisie mise en file ne bloque pas l'enchaînement, même si elle n'a pu
/// être enregistrée sur l'appareil : elle partira quand même. Un couloir en
/// lecture seule n'avait rien à enregistrer.
bool _letsMoveOn(EntrySaveOutcome outcome) => switch (outcome) {
  EntrySaveOutcome.saved ||
  EntrySaveOutcome.unchanged ||
  EntrySaveOutcome.notPersisted ||
  EntrySaveOutcome.readOnly => true,
  // L'officiel apprend que ses chiffres sont perdus avant de quitter la
  // série ; ils sont écartés, l'appui suivant passe.
  EntrySaveOutcome.forfeit ||
  EntrySaveOutcome.invalid ||
  EntrySaveOutcome.missingCode ||
  EntrySaveOutcome.notConnected => false,
};

class EntryEditor extends Notifier<EntryEditorState> {
  EntryEditor(this.key);

  final EntryKey key;

  /// Un autre compte connecté : rien de ce qu'a tapé le précédent ne reste.
  @override
  EntryEditorState build() {
    ref.watch(entryGateProvider(key.competitionId).select((g) => g.owner));
    return const EntryEditorState();
  }

  /// Gelé : rien ne se tape ni ne s'enregistre jusqu'à la reconnexion.
  bool get _frozen => ref.read(entryGateProvider(key.competitionId)).frozen;

  void openLane(int placeId) =>
      state = state.copyWith(openPlaceId: placeId, field: 0, replaceNext: true);

  void closeLane() => state = state.copyWith(openPlaceId: null);

  void selectField(int field) =>
      state = state.copyWith(field: field, replaceNext: true);

  void typeDigit(EntryLane lane, String digit) =>
      _edit(lane, (d) => typeChronoDigit(d, digit, replace: state.replaceNext));

  void eraseDigit(EntryLane lane) => _edit(lane, eraseChronoDigit);

  /// Vider un chrono est une correction comme une autre.
  void clearField(EntryLane lane) => _edit(lane, (_) => '');

  void _edit(EntryLane lane, String Function(String) change) {
    if (!chronosEditable(lane) || _frozen) return;
    final id = lane.lane.id;
    final digits = [...laneDigits(lane, state.drafts[id])];
    digits[state.field] = change(digits[state.field]);
    state = state.copyWith(
      drafts: {...state.drafts, id: digits},
      replaceNext: false,
    );
  }

  /// Met en file les chronos tapés pour [lane]. Ne rend la main qu'une fois
  /// la file enregistrée sur l'appareil, jamais après le réseau.
  Future<EntrySaveOutcome> saveChronos(EntryLane lane) async {
    if (_frozen) return EntrySaveOutcome.notConnected;
    if (!lane.editable) return EntrySaveOutcome.readOnly;
    final id = lane.lane.id;
    final draft = state.drafts[id];
    if (!chronosEditable(lane)) {
      // Tapés avant que le forfait soit lu : ils ne partiront jamais.
      final lost = draftChangesChronos(lane, draft);
      _dropDraft(id, draft);
      return lost ? EntrySaveOutcome.forfeit : EntrySaveOutcome.unchanged;
    }
    if (!hasUnsavedDraft(lane, draft)) {
      _dropDraft(id, draft);
      return EntrySaveOutcome.unchanged;
    }
    final chronos = draftChronos(draft!);
    if (chronos == null) return EntrySaveOutcome.invalid;
    final runRef = ref;
    final outcome = await _enqueue(lane, ResultChange(chronos: chronos));
    // La saisie est en file et s'affiche par-dessus le site : ses chiffres
    // tapés ne servent plus, sauf si l'officiel a continué à taper.
    if (runRef.mounted && _letsMoveOn(outcome)) _dropDraft(id, draft);
    return outcome;
  }

  /// Enregistre le couloir en grand, puis passe à la série suivante, le même
  /// couloir suivi. [moved] faux : pas de série après, ou rien n'a pu partir.
  Future<({EntrySaveOutcome outcome, bool moved})> saveAndNext(
    EntryLane? lane,
  ) async {
    final runRef = ref;
    final outcome = lane == null
        ? EntrySaveOutcome.unchanged
        : await saveChronos(lane);
    if (!runRef.mounted || !_letsMoveOn(outcome)) {
      return (outcome: outcome, moved: false);
    }
    return (outcome: outcome, moved: nextHeat());
  }

  /// Enregistre le couloir ouvert depuis « Tous », puis revient à la liste.
  Future<EntrySaveOutcome> saveAndClose(EntryLane lane) async {
    final runRef = ref;
    final outcome = await saveChronos(lane);
    if (runRef.mounted && _letsMoveOn(outcome)) closeLane();
    return outcome;
  }

  /// [code] est libre (aucune liste n'est publiée), mais pas vide.
  Future<EntrySaveOutcome> disqualify(EntryLane lane, String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return Future.value(EntrySaveOutcome.missingCode);
    return _mark(
      lane,
      ResultChange(mark: ResultMark.disqualified, code: trimmed),
    );
  }

  /// Les chiffres tapés pour le couloir ne servent plus : un forfait n'a pas
  /// de temps.
  Future<EntrySaveOutcome> forfeit(EntryLane lane) async {
    final runRef = ref;
    final draft = state.drafts[lane.lane.id];
    final outcome = await _mark(
      lane,
      const ResultChange(mark: ResultMark.forfeit),
    );
    final queued =
        outcome == EntrySaveOutcome.saved ||
        outcome == EntrySaveOutcome.notPersisted;
    if (runRef.mounted && queued) _dropDraft(lane.lane.id, draft);
    return outcome;
  }

  /// « Annuler la DQ » comme « Annuler le forfait » : retour au statut OK.
  Future<EntrySaveOutcome> cancelMark(EntryLane lane) =>
      _mark(lane, const ResultChange(mark: ResultMark.ok));

  Future<EntrySaveOutcome> _mark(EntryLane lane, ResultChange change) async {
    if (_frozen) return EntrySaveOutcome.notConnected;
    if (!lane.editable) return EntrySaveOutcome.readOnly;
    return _enqueue(lane, change);
  }

  bool previousHeat() =>
      _move(ref.read(entryNavigatorProvider(key).notifier).previous);

  bool nextHeat() => _move(ref.read(entryNavigatorProvider(key).notifier).next);

  /// Une autre série : son premier chrono attend le premier chiffre.
  bool _move(bool Function() move) {
    final moved = move();
    if (moved) {
      state = state.copyWith(openPlaceId: null, field: 0, replaceNext: true);
    }
    return moved;
  }

  Future<EntrySaveOutcome> _enqueue(EntryLane lane, ResultChange change) async {
    final entryId = lane.lane.entryId;
    if (entryId == null) return EntrySaveOutcome.readOnly;
    // La série affichée, si c'est bien celle du couloir : de quoi relire sa
    // course à l'envoi (résultats temporaires ou validés).
    final shown = ref.read(entryNavigatorProvider(key)).value?.entry;
    final entry = shown?.heat.seriesId == lane.result.seriesId ? shown : null;
    try {
      await ref
          .read(outboxProvider.notifier)
          .add(
            competitionId: key.competitionId,
            placeId: lane.lane.id,
            seriesId: lane.result.seriesId,
            entryId: entryId,
            resultId: lane.lane.resultId ?? lane.result.id,
            itemId: entry?.item.id,
            heatId: entry?.heat.id,
            change: change,
          );
    } on AuthException {
      return EntrySaveOutcome.notConnected;
    } on AppException {
      return EntrySaveOutcome.notPersisted;
    }
    return EntrySaveOutcome.saved;
  }

  void _dropDraft(int placeId, List<String>? draft) {
    if (draft == null || !identical(state.drafts[placeId], draft)) return;
    // Le champ montre de nouveau une valeur enregistrée : le chiffre suivant
    // la remplace, comme après le choix d'un champ.
    state = state.copyWith(
      drafts: {...state.drafts}..remove(placeId),
      replaceNext: true,
    );
  }
}

final entryEditorProvider = NotifierProvider.autoDispose
    .family<EntryEditor, EntryEditorState, EntryKey>(EntryEditor.new);

/// Le temps manuel des champs affichés, recalculé à chaque chiffre.
({int hundredths, ManualTimeRule rule})? draftManualTime(List<String> digits) =>
    manualTime([for (final d in digits) chronoValue(d)]);
