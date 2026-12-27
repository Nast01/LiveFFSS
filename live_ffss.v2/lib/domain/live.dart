import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:live_ffss_v2/domain/heat.dart';
import 'package:live_ffss_v2/domain/heat_results.dart';
import 'package:live_ffss_v2/domain/lane_assignment.dart';
import 'package:live_ffss_v2/domain/manual_timing.dart';
import 'package:live_ffss_v2/domain/meeting.dart';
import 'package:live_ffss_v2/domain/race_result.dart';
import 'package:live_ffss_v2/domain/run_status.dart';

part 'live.freezed.dart';

/// Le nombre de séries courues que l'onglet Live garde : au-delà, la liste
/// devient un second programme.
const int liveRecentLimit = 10;

/// Une série avec le créneau et la réunion qui la portent.
@freezed
abstract class LiveEntry with _$LiveEntry {
  const LiveEntry._();

  const factory LiveEntry({
    required Meeting meeting,
    required MeetingItem item,
    required Heat heat,
  }) = _LiveEntry;

  /// Le créneau donne l'heure quand FFSS n'en sert pas pour la série.
  DateTime? get start => heat.plannedStart ?? item.startTime;
}

/// Toutes les séries, dans l'ordre du programme.
List<LiveEntry> _entries(List<Meeting> meetings) => [
  for (final meeting in meetings)
    for (final item in meeting.items)
      for (final heat in item.heats)
        LiveEntry(meeting: meeting, item: item, heat: heat),
];

/// Les séries du Live : celles qui se courent (chambre d'appel ou en cours),
/// puis les dernières terminées et publiées.
///
/// L'heure est une date complète (le mapper place la série sur le jour de sa
/// réunion) : le tri tient donc sur plusieurs jours. Une série terminée sans
/// série FFSS n'a pas de résultats à montrer.
///
/// [started] : les séries « En attente » où un temps, une DQ ou un forfait
/// est déjà publié (`hasStartEvidence`) : le bureau ne les a pas passées en
/// cours, mais elles se courent. Une telle série est en cours tant qu'aucune
/// série plus loin dans le programme n'a commencé, courue ensuite.
({List<LiveEntry> running, List<LiveEntry> recent}) liveSelection(
  List<Meeting> meetings, {
  Set<int> started = const {},
}) {
  final entries = _entries(meetings);
  final order = {
    for (var i = 0; i < entries.length; i++) entries[i].heat.id: i,
  };
  final lastBegun = _lastBegun(entries, started);
  bool isStarted(LiveEntry e) =>
      e.heat.status == RunStatus.waiting &&
      e.heat.seriesId != null &&
      started.contains(e.heat.id);

  final running = [
    for (final entry in entries)
      if (entry.heat.status == RunStatus.marshalling ||
          entry.heat.status == RunStatus.inProgress ||
          (isStarted(entry) && order[entry.heat.id] == lastBegun))
        entry,
  ]..sort((a, b) => _compareStart(a, b, order, descending: false));

  final recent = [
    for (final entry in entries)
      if ((entry.heat.status == RunStatus.finished &&
              entry.heat.seriesId != null) ||
          (isStarted(entry) && order[entry.heat.id] != lastBegun))
        entry,
  ]..sort((a, b) => _compareStart(a, b, order, descending: true));

  return (running: running, recent: recent.take(liveRecentLimit).toList());
}

/// La place, dans le programme, de la dernière série commencée : en cours,
/// courue, ou déduite commencée ([started]). -1 si aucune.
int _lastBegun(List<LiveEntry> entries, Set<int> started) {
  var last = -1;
  for (var i = 0; i < entries.length; i++) {
    final heat = entries[i].heat;
    // La chambre d'appel n'en est pas : le bureau y appelle souvent la série
    // suivante pendant que la précédente se court encore.
    if (heat.status == RunStatus.inProgress ||
        heat.status == RunStatus.finished ||
        started.contains(heat.id)) {
      last = i;
    }
  }
  return last;
}

/// Combien de séries « En attente » la boucle rapide surveille au-delà de la
/// dernière commencée : celle qui suit, et la suivante si le bureau en saute
/// une.
const int liveStartWatch = 2;

/// Les séries « En attente » à surveiller (option D) : les [count] premières
/// après la dernière série commencée, qui ont une série FFSS où lire.
List<LiveEntry> startCandidates(
  List<Meeting> meetings,
  Set<int> started, {
  int count = liveStartWatch,
}) {
  final entries = _entries(meetings);
  return [
    for (final entry in entries.skip(_lastBegun(entries, started) + 1))
      if (entry.heat.status == RunStatus.waiting &&
          entry.heat.seriesId != null &&
          !started.contains(entry.heat.id))
        entry,
  ].take(count).toList();
}

/// Vrai quand une ligne de la série porte un chrono, un temps du juge, une
/// DQ ou un forfait : la série se court. Un statut « OK » seul ne dit rien.
bool hasStartEvidence(Map<int, RaceResult> results) => results.values.any(
  (r) =>
      r.chronos.any((c) => c != null) ||
      (r.time ?? 0) > 0 ||
      r.status == statusDisqualified ||
      r.status == statusForfeit,
);

/// Vrai quand chaque place occupée de la série a son issue publiée par le
/// site ([lanes], complétées par `withHeatResults` sans saisie locale) : la
/// boucle rapide peut la laisser.
bool isHeatSettled(List<LaneAssignment> lanes) {
  final occupied = lanes.where((l) => !l.isEmpty).toList();
  return occupied.isNotEmpty && occupied.every(hasLaneOutcome);
}

/// Une série sans heure passe en fin dans les deux sens. À heure égale,
/// l'ordre du programme départage (inversé pour les plus récentes d'abord).
int _compareStart(
  LiveEntry a,
  LiveEntry b,
  Map<int, int> order, {
  required bool descending,
}) {
  final sa = a.start;
  final sb = b.start;
  if (sa == null || sb == null) {
    if (sa == null && sb == null) {
      return _byProgram(a, b, order, descending);
    }
    return sa == null ? 1 : -1;
  }
  final byTime = descending ? sb.compareTo(sa) : sa.compareTo(sb);
  return byTime != 0 ? byTime : _byProgram(a, b, order, descending);
}

int _byProgram(LiveEntry a, LiveEntry b, Map<int, int> order, bool descending) {
  final byOrder = order[a.heat.id]!.compareTo(order[b.heat.id]!);
  return descending ? -byOrder : byOrder;
}

/// Temporaire tant que la série n'est pas terminée, ou que le libellé FFSS
/// ne dit pas autre chose.
bool isProvisional(Heat heat) =>
    heat.status != RunStatus.finished || heat.resultsProvisional;

/// Un temps du juge ne fige un couloir qu'une fois la série validée dans V3 :
/// V3 publie aussi ses résultats temporaires, course « En cours », que
/// l'officiel doit encore pouvoir corriger depuis l'app ; il passe la course
/// à « Terminé » à la validation. Le libellé « Résultats temporaires » ne
/// compte pas : il attend la validation sur le site, pas celle de V3.
bool isLockedByJudge(RaceResult result, Heat heat) =>
    isValidatedByJudge(result) && heat.status == RunStatus.finished;

/// Vrai dès qu'une place porte un temps, une DQ, un forfait ou un autre
/// statut : un statut « OK » sans temps n'est pas un résultat.
bool hasPublishedResults(Iterable<LaneAssignment> lanes) =>
    lanes.any(hasLaneOutcome);

/// Les places occupées : d'abord celles qui ont une place dans la série, par
/// place croissante (un ex aequo garde l'ordre des couloirs), puis celles qui
/// n'ont qu'un temps manuel ([manualTimes], par id de place), par temps, et
/// les autres par couloir. Un temps manuel ne donne pas de place : il n'est
/// pas définitif. [places] évite de recalculer `heatPlaces` quand l'appelant
/// l'a déjà.
List<LaneAssignment> resultOrder(
  List<LaneAssignment> lanes, {
  Map<int, int>? places,
  Map<int, ManualTime> manualTimes = const {},
}) {
  final placeOf = places ?? heatPlaces(lanes);
  final occupied = [
    for (final lane in lanes)
      if (!lane.isEmpty) lane,
  ]..sort((a, b) => a.lane.compareTo(b.lane));
  final placed = occupied.where((l) => placeOf.containsKey(l.id)).toList()
    // `List.sort` n'est pas stable : le couloir départage les ex aequo.
    ..sort((a, b) {
      final byPlace = placeOf[a.id]!.compareTo(placeOf[b.id]!);
      return byPlace != 0 ? byPlace : a.lane.compareTo(b.lane);
    });
  final unplaced = [
    for (final lane in occupied)
      if (!placeOf.containsKey(lane.id)) lane,
  ];
  final manual = unplaced.where((l) => manualTimes.containsKey(l.id)).toList()
    ..sort((a, b) {
      final byTime = manualTimes[a.id]!.hundredths.compareTo(
        manualTimes[b.id]!.hundredths,
      );
      return byTime != 0 ? byTime : a.lane.compareTo(b.lane);
    });
  return [
    ...placed,
    ...manual,
    for (final lane in unplaced)
      if (!manualTimes.containsKey(lane.id)) lane,
  ];
}

/// La première série « En attente » dans l'ordre du programme, pour l'état
/// où rien ne se court.
LiveEntry? nextScheduled(List<Meeting> meetings) {
  for (final entry in _entries(meetings)) {
    if (entry.heat.status == RunStatus.waiting) return entry;
  }
  return null;
}

/// Le rang de la série parmi celles de la même épreuve et du même tour
/// (« Série 4/10 »). V3 peut répartir les séries d'un tour sur plusieurs
/// créneaux, d'où le regroupement par partie et non par créneau. Un créneau
/// sans partie forme son propre groupe.
({int position, int total}) heatPosition(
  List<Meeting> meetings,
  LiveEntry entry,
) {
  final key = _roundOf(entry);
  final group = [
    for (final other in _entries(meetings))
      if (_roundOf(other) == key) other.heat,
  ]..sort(_byHeatNumber);

  return (position: group.indexOf(entry.heat) + 1, total: group.length);
}

String _roundOf(LiveEntry e) =>
    '${e.heat.raceId}|'
    '${e.item.roundId != null ? 'r${e.item.roundId}' : 'c${e.item.id}'}';

int _byHeatNumber(Heat a, Heat b) {
  final early = DateTime(0);
  final order = a.number.compareTo(b.number);
  if (order != 0) return order;
  return (a.plannedStart ?? early).compareTo(b.plannedStart ?? early);
}

/// Les séries qu'un officiel peut saisir, dans l'ordre où ‹ › les parcourt :
/// les tours dans l'ordre du programme, et toutes les séries d'un tour avant
/// le suivant, même réparties sur plusieurs créneaux. Une série sans série
/// FFSS (finale pas encore générée) n'a rien où écrire.
List<LiveEntry> entrySequence(List<Meeting> meetings) {
  final entries = _entries(meetings);
  final order = {
    for (var i = 0; i < entries.length; i++) entries[i].heat.id: i,
  };
  final rounds = <String, List<LiveEntry>>{};
  for (final entry in entries) {
    if (entry.heat.seriesId == null) continue;
    rounds.putIfAbsent(_roundOf(entry), () => []).add(entry);
  }
  // `List.sort` n'est pas stable : l'ordre du programme départage, pour que
  // ‹ puis › ramène toujours à la même série.
  int compare(LiveEntry a, LiveEntry b) {
    final byNumber = _byHeatNumber(a.heat, b.heat);
    return byNumber != 0
        ? byNumber
        : order[a.heat.id]!.compareTo(order[b.heat.id]!);
  }

  return [for (final round in rounds.values) ...round..sort(compare)];
}
