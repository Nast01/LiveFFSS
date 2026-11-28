import 'package:flutter_test/flutter_test.dart';
import 'package:live_ffss_v2/domain/heat.dart';
import 'package:live_ffss_v2/domain/heat_results.dart';
import 'package:live_ffss_v2/domain/lane_assignment.dart';
import 'package:live_ffss_v2/domain/live.dart';
import 'package:live_ffss_v2/domain/meeting.dart';
import 'package:live_ffss_v2/domain/outbox.dart';
import 'package:live_ffss_v2/domain/race_result.dart';
import 'package:live_ffss_v2/domain/run_status.dart';

Heat _heat(int id, RunStatus status, {int? seriesId = 0}) => Heat(
  id: id,
  name: 'Série $id',
  number: id,
  status: status,
  seriesId: seriesId == 0 ? 100 + id : seriesId,
  plannedStart: DateTime(2026, 3, 27, 9, id),
);

List<Meeting> _programme(List<Heat> heats) => [
  Meeting(
    id: 1,
    name: 'R1',
    day: DateTime(2026, 3, 27),
    items: [MeetingItem(id: 10, name: 'C10', heats: heats)],
  ),
];

OutboxOperation _op({
  OutboxState state = OutboxState.pending,
  DateTime? sentAt,
  ResultChange change = const ResultChange(chronos: [3300, null, null]),
}) => OutboxOperation(
  id: 'a',
  account: 'officiel',
  competitionId: 1,
  placeId: 11,
  seriesId: 101,
  entryId: 511,
  change: change,
  state: state,
  sentAt: sentAt,
);

void main() {
  group('liveSelection : séries déduites commencées (option D)', () {
    test('une série en attente commencée se montre en cours', () {
      final heats = [
        _heat(1, RunStatus.finished),
        _heat(2, RunStatus.waiting),
        _heat(3, RunStatus.waiting),
      ];
      final selection = liveSelection(_programme(heats), started: {2});
      expect(selection.running.map((e) => e.heat.id), [2]);
      expect(selection.recent.map((e) => e.heat.id), [1]);
    });

    test('elle passe aux courues quand une série plus loin commence', () {
      final heats = [
        _heat(1, RunStatus.waiting),
        _heat(2, RunStatus.waiting),
        _heat(3, RunStatus.waiting),
      ];
      final selection = liveSelection(_programme(heats), started: {1, 2});
      expect(selection.running.map((e) => e.heat.id), [2]);
      expect(selection.recent.map((e) => e.heat.id), [1]);
    });

    test("la chambre d'appel ne fait pas sortir la série qui se court", () {
      final heats = [
        _heat(1, RunStatus.waiting),
        _heat(2, RunStatus.marshalling),
      ];
      final selection = liveSelection(_programme(heats), started: {1});
      expect(selection.running.map((e) => e.heat.id), [1, 2]);
    });
  });

  group('startCandidates', () {
    test('les deux séries en attente après la dernière commencée', () {
      final heats = [
        _heat(1, RunStatus.finished),
        _heat(2, RunStatus.marshalling),
        _heat(3, RunStatus.waiting),
        _heat(4, RunStatus.waiting),
        _heat(5, RunStatus.waiting),
      ];
      expect(
        startCandidates(_programme(heats), const {}).map((e) => e.heat.id),
        [3, 4],
      );
      expect(startCandidates(_programme(heats), {3}).map((e) => e.heat.id), [
        4,
        5,
      ]);
    });

    test('une série sans série FFSS est sautée', () {
      final heats = [
        _heat(1, RunStatus.waiting, seriesId: null),
        _heat(2, RunStatus.waiting),
      ];
      expect(
        startCandidates(_programme(heats), const {}).map((e) => e.heat.id),
        [2],
      );
    });
  });

  group('hasStartEvidence', () {
    RaceResult r({
      List<int?> chronos = const [null, null, null],
      int? time,
      int status = statusOk,
    }) => RaceResult(
      seriesId: 1,
      entryId: 1,
      chronos: chronos,
      time: time,
      status: status,
    );

    test('un chrono, un temps du juge, une DQ ou un forfait', () {
      expect(
        hasStartEvidence({
          1: r(chronos: [3300, null, null]),
        }),
        isTrue,
      );
      expect(hasStartEvidence({1: r(time: 3300)}), isTrue);
      expect(hasStartEvidence({1: r(status: statusDisqualified)}), isTrue);
      expect(hasStartEvidence({1: r(status: statusForfeit)}), isTrue);
    });

    test('un statut « OK » seul ne dit rien', () {
      expect(hasStartEvidence({1: r()}), isFalse);
      expect(hasStartEvidence(const {}), isFalse);
    });
  });

  group('isHeatSettled', () {
    LaneAssignment lane(
      int id, {
      Performance? performance,
      bool empty = false,
    }) => LaneAssignment(
      id: id,
      lane: id,
      athletes: empty ? const [] : ['Nageur $id'],
      performance: performance,
    );

    test('chaque place occupée a son issue', () {
      expect(
        isHeatSettled([
          lane(1, performance: const Performance(timeHundredths: 3300)),
          lane(2, performance: const Performance(isDisqualified: true)),
          lane(3, empty: true),
        ]),
        isTrue,
      );
    });

    test('une place sans issue, ou rien de lu : pas encore', () {
      expect(
        isHeatSettled([
          lane(1, performance: const Performance(timeHundredths: 3300)),
          lane(2),
        ]),
        isFalse,
      );
      expect(isHeatSettled(const []), isFalse);
    });
  });

  group('withLocalEntries', () {
    final readAt = DateTime(2026, 3, 27, 10);

    test('une saisie en file complète la série', () {
      final merged = withLocalEntries(
        const {},
        seriesId: 101,
        ops: [_op()],
        readAt: readAt,
      );
      expect(merged[511]!.chronos, [3300, null, null]);
    });

    test('le site passe devant : temps du juge, DQ, forfait', () {
      for (final server in const [
        RaceResult(seriesId: 101, entryId: 511, time: 3290),
        RaceResult(seriesId: 101, entryId: 511, status: statusDisqualified),
        RaceResult(seriesId: 101, entryId: 511, status: statusForfeit),
      ]) {
        final merged = withLocalEntries(
          {511: server},
          seriesId: 101,
          ops: [_op(change: const ResultChange(mark: ResultMark.ok))],
          readAt: readAt,
        );
        expect(merged[511], server);
      }
    });

    test('une saisie envoyée avant la lecture y est déjà', () {
      const server = RaceResult(seriesId: 101, entryId: 511);
      final before = withLocalEntries(
        {511: server},
        seriesId: 101,
        ops: [
          _op(
            state: OutboxState.sent,
            sentAt: readAt.subtract(const Duration(seconds: 1)),
          ),
        ],
        readAt: readAt,
      );
      expect(before[511], server);

      final after = withLocalEntries(
        {511: server},
        seriesId: 101,
        ops: [_op(state: OutboxState.sent, sentAt: readAt)],
        readAt: readAt,
      );
      expect(after[511]!.chronos, [3300, null, null]);
    });

    test('une saisie refusée ou d\'une autre série est ignorée', () {
      expect(
        withLocalEntries(
          const {},
          seriesId: 101,
          ops: [_op(state: OutboxState.rejected)],
          readAt: readAt,
        ),
        isEmpty,
      );
      expect(
        withLocalEntries(const {}, seriesId: 999, ops: [_op()], readAt: readAt),
        isEmpty,
      );
    });
  });
}
