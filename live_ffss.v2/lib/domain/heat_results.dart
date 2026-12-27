import 'package:live_ffss_v2/domain/lane_assignment.dart';
import 'package:live_ffss_v2/domain/outbox.dart';
import 'package:live_ffss_v2/domain/race_result.dart';

/// Vrai si la place dit déjà son issue : un temps, une DQ ou un forfait
/// explicites. Un autre statut sans temps (« F/DQ », retombée du site quand
/// `statut` a été omis) ne dit rien : la place reste sans résultat
/// (décision du 2026-11-28).
bool hasLaneOutcome(LaneAssignment lane) {
  final performance = lane.performance;
  return isLaneForfeit(lane) ||
      (performance != null &&
          (performance.isExplicitDisqualification || performance.hasTime));
}

/// Forfait lu sur l'engagement ou sur le résultat.
bool isLaneForfeit(LaneAssignment lane) =>
    lane.forfeit == true || (lane.performance?.isExplicitForfeit ?? false);

/// Les places de [lanes] complétées par les résultats de leur série
/// ([results], par engagement, lus sur `serie/:id`). La place ne porte un
/// résultat que s'il lui a été rattaché à sa création : une DQ, un forfait ou
/// un temps du juge posés sur un résultat non rattaché ne se lisent que sur
/// la série. Ce que la place dit déjà l'emporte. Le statut 3 n'est que la
/// valeur de repli du site pour un `statut` omis, pas une décision.
List<LaneAssignment> withHeatResults(
  List<LaneAssignment> lanes,
  Map<int, RaceResult> results,
) => [
  for (final lane in lanes)
    if (results[lane.entryId] case final result? when !hasLaneOutcome(lane))
      _withResult(lane, result)
    else
      lane,
];

LaneAssignment _withResult(LaneAssignment lane, RaceResult result) {
  final performance = lane.performance ?? const Performance();
  final time = result.time;
  if (result.status == statusDisqualified) {
    final code = result.complement.trim();
    return lane.copyWith(
      performance: performance.copyWith(
        statusLabel: 'DQ',
        isDisqualified: true,
        disqualificationCode: code.isEmpty ? null : code,
      ),
    );
  }
  // Sans performance, la place s'affiche « Forfait » comme un forfait lu sur
  // l'engagement.
  if (result.status == statusForfeit) {
    return lane.copyWith(forfeit: true, performance: null);
  }
  if (result.status == statusOk && time != null && time > unreadableJudgeTime) {
    return lane.copyWith(
      performance: performance.copyWith(
        time: ffssTimeLabel(time),
        timeHundredths: time,
      ),
    );
  }
  return lane;
}

/// `00'44"86` : un temps comme FFSS le publie sur une place.
String ffssTimeLabel(int hundredths) {
  String two(int value) => value.toString().padLeft(2, '0');
  return "${two(hundredths ~/ 6000)}'${two(hundredths % 6000 ~/ 100)}"
      '"${two(hundredths % 100)}';
}

/// Vrai quand le site a tranché le résultat : temps du juge, DQ ou forfait.
/// Une saisie locale ne passe plus devant.
bool isSettledBySite(RaceResult result) =>
    isValidatedByJudge(result) ||
    result.status == statusDisqualified ||
    result.status == statusForfeit;

/// [results] (une série lue à [readAt], par engagement) complétés par les
/// saisies de ce téléphone que le site ne montre pas encore : en file, ou
/// envoyées après la lecture. Le site l'emporte : un résultat qu'il a
/// tranché (`isSettledBySite`) reste tel quel.
Map<int, RaceResult> withLocalEntries(
  Map<int, RaceResult> results, {
  required int seriesId,
  required Iterable<OutboxOperation> ops,
  required DateTime? readAt,
}) {
  final merged = {...results};
  for (final op in ops) {
    if (op.seriesId != seriesId || !isUnreadBySite(op, readAt)) continue;
    final server =
        merged[op.entryId] ??
        RaceResult(seriesId: seriesId, entryId: op.entryId);
    if (isSettledBySite(server)) continue;
    merged[op.entryId] = applyChange(server, op.change);
  }
  return merged;
}

/// Une saisie que la lecture faite à [readAt] ne peut pas montrer : encore
/// en file, ou envoyée après elle. Jamais lue : toute saisie non refusée.
bool isUnreadBySite(OutboxOperation op, DateTime? readAt) {
  switch (op.state) {
    case OutboxState.pending:
      return true;
    case OutboxState.rejected:
      return false;
    case OutboxState.sent:
      final sentAt = op.sentAt;
      return readAt == null || (sentAt != null && !sentAt.isBefore(readAt));
  }
}

/// Les chronos de chaque engagement, pour `manualTimesOfLanes`.
Map<int, List<int?>> chronosOf(Map<int, RaceResult> results) => {
  for (final MapEntry(:key, :value) in results.entries) key: value.chronos,
};
