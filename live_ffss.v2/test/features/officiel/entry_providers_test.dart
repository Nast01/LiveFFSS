import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:live_ffss_v2/core/errors/app_exception.dart';
import 'package:live_ffss_v2/core/providers.dart';
import 'package:live_ffss_v2/data/repositories/meeting_repository.dart';
import 'package:live_ffss_v2/data/repositories/result_repository.dart';
import 'package:live_ffss_v2/domain/account.dart';
import 'package:live_ffss_v2/domain/competition_roles.dart';
import 'package:live_ffss_v2/domain/heat.dart';
import 'package:live_ffss_v2/domain/lane_assignment.dart';
import 'package:live_ffss_v2/domain/manual_timing.dart';
import 'package:live_ffss_v2/domain/meeting.dart';
import 'package:live_ffss_v2/domain/outbox.dart';
import 'package:live_ffss_v2/domain/programme.dart';
import 'package:live_ffss_v2/domain/race_result.dart';
import 'package:live_ffss_v2/domain/run_status.dart';
import 'package:live_ffss_v2/features/auth/competition_roles.dart';
import 'package:live_ffss_v2/features/auth/session.dart';
import 'package:live_ffss_v2/features/officiel/entry_providers.dart';
import 'package:live_ffss_v2/features/officiel/entry_view.dart';
import 'package:live_ffss_v2/features/officiel/outbox_service.dart';
import 'package:live_ffss_v2/features/programme/programme_providers.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/in_memory_local_store.dart';

/// Un stockage qui refuse d'écrire.
class _FailingStore extends InMemoryLocalStore {
  @override
  Future<void> write(String key, String value) async =>
      throw const UnknownException('stockage');
}

class _MockMeetingRepository extends Mock implements MeetingRepository {}

class _MockResultRepository extends Mock implements ResultRepository {}

class _FakeSession extends SessionNotifier {
  _FakeSession(this._account);

  final Account? _account;

  @override
  Future<Account?> build() async => _account;

  /// Une expiration, une déconnexion ou une connexion.
  void set(Account? account) => state = AsyncData(account);
}

typedef _Added = ({int placeId, int seriesId, int entryId, int? resultId});

/// La file d'envoi sans envoi : ce que la saisie y met, et l'échec voulu.
class _FakeOutbox extends OutboxService {
  final List<
    ({_Added where, ({int? itemId, int? heatId}) run, ResultChange change})
  >
  added = [];
  AppException? failure;
  bool queueOnFailure = true;

  @override
  List<OutboxOperation> build() => const [];

  @override
  Future<void> add({
    required int competitionId,
    required int placeId,
    required int seriesId,
    required int entryId,
    int? resultId,
    int? itemId,
    int? heatId,
    required ResultChange change,
  }) async {
    final error = failure;
    if (error is AuthException) throw error;
    added.add((
      where: (
        placeId: placeId,
        seriesId: seriesId,
        entryId: entryId,
        resultId: resultId,
      ),
      run: (itemId: itemId, heatId: heatId),
      change: change,
    ));
    state = enqueue(
      state,
      OutboxOperation(
        id: '${added.length}',
        account: 'DUPONT Jean',
        competitionId: competitionId,
        placeId: placeId,
        seriesId: seriesId,
        entryId: entryId,
        resultId: resultId,
        change: change,
      ),
    );
    if (error != null) throw error;
  }
}

const _competition = 1416;

Heat _heat(
  int id, {
  int number = 1,
  List<int> places = const [],
  RunStatus status = RunStatus.inProgress,
}) => Heat(
  id: id,
  name: 'Série $number',
  number: number,
  status: status,
  raceId: 1,
  raceName: '100m',
  seriesId: id * 10,
  placeIds: places,
);

Programme _programme({RunStatus firstStatus = RunStatus.inProgress}) =>
    Programme(
      meetings: [
        Meeting(
          id: 1,
          name: 'R1',
          day: DateTime(2026, 10, 18),
          items: [
            MeetingItem(
              id: 7,
              name: 'C7',
              roundId: 100,
              heats: [
                _heat(1, places: [11, 12], status: firstStatus),
                _heat(2, number: 2, places: [21]),
                _heat(3, number: 3, places: [31]),
              ],
            ),
          ],
        ),
      ],
    );

LaneAssignment _lane(int id, int number) => LaneAssignment(
  id: id,
  lane: number,
  athletes: ['Nageur $id'],
  entryId: id + 100,
  resultId: id + 900,
);

void main() {
  late _MockMeetingRepository meetings;
  late _MockResultRepository results;
  late InMemoryLocalStore local;
  late _FakeOutbox outbox;
  late Map<int, RaceResult> heatResults;
  late DateTime now;

  setUpAll(() => registerFallbackValue(<int>[]));

  setUp(() {
    meetings = _MockMeetingRepository();
    results = _MockResultRepository();
    local = InMemoryLocalStore();
    outbox = _FakeOutbox();
    heatResults = {};
    now = DateTime(2026, 10, 18, 10);
    when(
      () => meetings.getProgramme(_competition),
    ).thenAnswer((_) async => _programme());
    when(() => meetings.getLanes(any())).thenAnswer((invocation) async {
      final ids = invocation.positionalArguments.single as Iterable<int>;
      return {for (final id in ids) id: _lane(id, id % 10)};
    });
    when(
      () => results.getHeatResults(any()),
    ).thenAnswer((_) async => heatResults);
  });

  ProviderContainer container({
    Account? account = const Account(label: 'DUPONT Jean'),
    Override? roles,
    List<Override> overrides = const [],
  }) {
    final c = ProviderContainer(
      overrides: [
        roles ??
            competitionRolesProvider.overrideWith(
              (ref, id) async => const CompetitionRoles(roles: ['officiel']),
            ),
        meetingRepositoryProvider.overrideWithValue(meetings),
        resultRepositoryProvider.overrideWithValue(results),
        localStoreProvider.overrideWithValue(local),
        sessionProvider.overrideWith(() => _FakeSession(account)),
        outboxProvider.overrideWith(() => outbox),
        clockProvider.overrideWithValue(() => now),
        ...overrides,
      ],
      retry: noRetry,
    );
    addTearDown(c.dispose);
    return c;
  }

  const key = (competitionId: _competition, itemId: 7, heatId: 1);
  const heatKey = (competitionId: _competition, heatId: 1);

  /// Les couloirs de la série 1, une fois lus.
  Future<List<EntryLane>> lanesOf(ProviderContainer c) async {
    c.listen(entryLanesProvider(heatKey), (_, _) {});
    c.listen(entryEditorProvider(key), (_, _) {});
    c.listen(entryNavigatorProvider(key), (_, _) {});
    await c.read(entryHeatProvider(heatKey).future);
    return c.read(entryLanesProvider(heatKey)).value!;
  }

  group('entryAccess', () {
    test('en attente des rôles, puis ouverte aux seuls officiels', () async {
      final roles = Completer<CompetitionRoles>();
      final c = container(
        roles: competitionRolesProvider.overrideWith((ref, id) => roles.future),
      );
      c.listen(entryAccessProvider(_competition), (_, _) {});
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.checking);

      roles.complete(const CompetitionRoles(roles: ['public', 'officiel']));
      await c.read(competitionRolesProvider(_competition).future);
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.allowed);
    });

    test('une relecture des rôles garde la saisie ouverte', () async {
      var reads = 0;
      final second = Completer<CompetitionRoles>();
      final c = container(
        roles: competitionRolesProvider.overrideWith(
          (ref, id) => ++reads == 1
              ? Future.value(const CompetitionRoles(roles: ['officiel']))
              : second.future,
        ),
      );
      c.listen(entryAccessProvider(_competition), (_, _) {});
      await c.read(competitionRolesProvider(_competition).future);
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.allowed);

      c.invalidate(competitionRolesProvider(_competition));
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.allowed);

      second.complete(const CompetitionRoles(roles: ['public']));
      await c.read(competitionRolesProvider(_competition).future);
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.denied);
    });

    test('une relecture après un refus attend, sans refuser', () async {
      var reads = 0;
      final second = Completer<CompetitionRoles>();
      final c = container(
        roles: competitionRolesProvider.overrideWith(
          (ref, id) => ++reads == 1
              ? Future.value(const CompetitionRoles(roles: ['public']))
              : second.future,
        ),
      );
      c.listen(entryAccessProvider(_competition), (_, _) {});
      await c.read(competitionRolesProvider(_competition).future);
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.denied);

      c.invalidate(competitionRolesProvider(_competition));
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.checking);

      second.complete(const CompetitionRoles(roles: ['officiel']));
      await c.read(competitionRolesProvider(_competition).future);
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.allowed);
    });

    test('un licencié n\'y entre pas', () async {
      final c = container(
        roles: competitionRolesProvider.overrideWith(
          (ref, id) async =>
              const CompetitionRoles(roles: ['public', 'licencie']),
        ),
      );
      c.listen(entryAccessProvider(_competition), (_, _) {});
      await c.read(competitionRolesProvider(_competition).future);
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.denied);
    });

    test('rôles illisibles sans session : refus, rien à vérifier', () async {
      final c = container(
        account: null,
        roles: competitionRolesProvider.overrideWith(
          (ref, id) async => throw const NetworkException('hors ligne'),
        ),
      );
      c.listen(entryAccessProvider(_competition), (_, _) {});
      await expectLater(
        c.read(competitionRolesProvider(_competition).future),
        throwsA(isA<NetworkException>()),
      );
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.denied);
    });

    test('le rafraîchissement de la série relit des rôles en échec', () async {
      var reads = 0;
      final c = container(
        roles: competitionRolesProvider.overrideWith((ref, id) async {
          if (++reads == 1) throw const NetworkException('hors ligne');
          return const CompetitionRoles(roles: ['officiel']);
        }),
      );
      c.listen(entryAccessProvider(_competition), (_, _) {});
      c.listen(entryHeatProvider(heatKey), (_, _) {});
      await c.read(entryHeatProvider(heatKey).future);
      await expectLater(
        c.read(competitionRolesProvider(_competition).future),
        throwsA(isA<NetworkException>()),
      );
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.unverified);

      await c.read(entryHeatProvider(heatKey).notifier).refresh();
      await c.read(competitionRolesProvider(_competition).future);

      expect(reads, 2);
      expect(c.read(entryAccessProvider(_competition)), EntryAccess.allowed);

      // Des rôles lus ne sont pas relus.
      await c.read(entryHeatProvider(heatKey).notifier).refresh();
      expect(reads, 2);
    });
  });

  test('la clé de l\'écran tient tant qu\'il est montré, puis reprend '
      'la série de l\'adresse', () {
    const opened = (competitionId: _competition, itemId: 7, heatId: 1);
    const route = (competitionId: _competition, itemId: 7, heatId: 3);
    const allowed = (access: EntryAccess.allowed, frozen: false, owner: 'A');
    const frozen = (access: EntryAccess.denied, frozen: true, owner: 'A');
    const denied = (access: EntryAccess.denied, frozen: false, owner: null);
    const checking = (access: EntryAccess.checking, frozen: false, owner: null);

    expect(entryScreenKey(allowed, null, route), route);
    expect(entryScreenKey(allowed, opened, route), opened);
    expect(entryScreenKey(frozen, opened, route), opened);
    expect(entryScreenKey(denied, opened, route), isNull);
    expect(entryScreenKey(checking, opened, route), isNull);
  });

  group('session perdue pendant la saisie', () {
    const jean = Account(label: 'DUPONT Jean');
    const paul = Account(label: 'MARTIN Paul');

    /// Les rôles de chaque compte, relus quand la session change.
    Override rolesOf(Map<String, CompetitionRoles> byAccount) =>
        competitionRolesProvider.overrideWith((ref, id) async {
          final account = await ref.watch(sessionProvider.future);
          if (account == null) return const CompetitionRoles(roles: ['public']);
          return byAccount[account.label] ??
              const CompetitionRoles(roles: ['public', 'licencie']);
        });

    _FakeSession session(ProviderContainer c) =>
        c.read(sessionProvider.notifier) as _FakeSession;

    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    Future<(ProviderContainer, EntryLane)> openWithDraft(
      Map<String, CompetitionRoles> byAccount,
    ) async {
      final c = container(roles: rolesOf(byAccount));
      c.listen(entryGateProvider(_competition), (_, _) {});
      final lane = (await lanesOf(c)).first;
      await settle();
      expect(c.read(entryGateProvider(_competition)), (
        access: EntryAccess.allowed,
        frozen: false,
        owner: 'DUPONT Jean',
      ));
      c.read(entryEditorProvider(key).notifier)
        ..typeDigit(lane, '5')
        ..typeDigit(lane, '0')
        ..typeDigit(lane, '1')
        ..typeDigit(lane, '2');
      return (c, lane);
    }

    test('expirée : l\'écran reste, gelé, ses chiffres gardés ; le même '
        'compte reconnecté reprend où il en était', () async {
      final (c, lane) = await openWithDraft({
        'DUPONT Jean': const CompetitionRoles(roles: ['officiel']),
      });
      final editor = c.read(entryEditorProvider(key).notifier);
      expect(editor.nextHeat(), isTrue);

      session(c).set(null);
      await settle();

      expect(c.read(entryGateProvider(_competition)), (
        access: EntryAccess.denied,
        frozen: true,
        owner: 'DUPONT Jean',
      ));
      editor.typeDigit(lane, '9');
      expect(c.read(entryEditorProvider(key)).drafts[11], ['5012', '', '']);
      expect(await editor.saveChronos(lane), EntrySaveOutcome.notConnected);
      expect(await editor.forfeit(lane), EntrySaveOutcome.notConnected);
      expect(outbox.added, isEmpty);

      session(c).set(jean);
      // Ses droits se relisent : l'écran reste gelé en attendant.
      expect(c.read(entryGateProvider(_competition)).frozen, isTrue);
      await settle();

      expect(c.read(entryGateProvider(_competition)), (
        access: EntryAccess.allowed,
        frozen: false,
        owner: 'DUPONT Jean',
      ));
      expect(c.read(entryEditorProvider(key)).drafts[11], ['5012', '', '']);
      expect(c.read(entryNavigatorProvider(key)).value?.entry.heat.id, 2);
      expect(await editor.saveChronos(lane), EntrySaveOutcome.saved);
    });

    test('un autre compte connecté : les chiffres du précédent sont '
        'écartés', () async {
      final (c, _) = await openWithDraft({
        'DUPONT Jean': const CompetitionRoles(roles: ['officiel']),
        'MARTIN Paul': const CompetitionRoles(roles: ['officiel']),
      });

      session(c).set(null);
      await settle();
      session(c).set(paul);
      await settle();

      expect(c.read(entryGateProvider(_competition)), (
        access: EntryAccess.allowed,
        frozen: false,
        owner: 'MARTIN Paul',
      ));
      expect(c.read(entryEditorProvider(key)).drafts, isEmpty);
    });

    test('le même compte reconnecté sans droit : l\'écran se ferme', () async {
      var rights = const CompetitionRoles(roles: ['officiel']);
      final c = container(
        roles: competitionRolesProvider.overrideWith((ref, id) async {
          final account = await ref.watch(sessionProvider.future);
          return account == null
              ? const CompetitionRoles(roles: ['public'])
              : rights;
        }),
      );
      c.listen(entryGateProvider(_competition), (_, _) {});
      await lanesOf(c);
      await settle();

      session(c).set(null);
      await settle();
      rights = const CompetitionRoles(roles: ['public', 'licencie']);
      session(c).set(jean);
      await settle();

      expect(c.read(entryGateProvider(_competition)), (
        access: EntryAccess.denied,
        frozen: false,
        owner: null,
      ));
    });

    test(
      'des droits non vérifiés à la reconnexion : l\'écran reste gelé',
      () async {
        var fail = false;
        final c = container(
          roles: competitionRolesProvider.overrideWith((ref, id) async {
            final account = await ref.watch(sessionProvider.future);
            if (account == null) {
              return const CompetitionRoles(roles: ['public']);
            }
            if (fail) throw const NetworkException('hors ligne');
            return const CompetitionRoles(roles: ['officiel']);
          }),
        );
        c.listen(entryGateProvider(_competition), (_, _) {});
        await lanesOf(c);
        await settle();

        session(c).set(null);
        await settle();
        fail = true;
        session(c).set(jean);
        await settle();

        expect(c.read(entryGateProvider(_competition)), (
          access: EntryAccess.unverified,
          frozen: true,
          owner: 'DUPONT Jean',
        ));
      },
    );
  });

  group('filtre de couloir', () {
    test('« Tous » par défaut, puis le couloir choisi, gardé sur l\'appareil '
        'par compétition', () async {
      final c = container();
      c.listen(entryLaneFilterProvider(_competition), (_, _) {});
      expect(
        await c.read(entryLaneFilterProvider(_competition).future),
        isNull,
      );

      await c.read(entryLaneFilterProvider(_competition).notifier).select(3);
      expect(local.values['entry_lane_filter_1416'], '3');

      final relaunched = container();
      expect(
        await relaunched.read(entryLaneFilterProvider(_competition).future),
        3,
      );
      expect(
        await relaunched.read(entryLaneFilterProvider(1500).future),
        isNull,
      );
    });

    test(
      'revenir à « Tous » l\'efface ; une valeur illisible vaut « Tous »',
      () async {
        local.values['entry_lane_filter_1416'] = '3';
        final c = container();
        c.listen(entryLaneFilterProvider(_competition), (_, _) {});
        await c.read(entryLaneFilterProvider(_competition).future);
        await c
            .read(entryLaneFilterProvider(_competition).notifier)
            .select(null);
        expect(local.values, isEmpty);

        local.values['entry_lane_filter_1416'] = 'x';
        expect(
          await container().read(entryLaneFilterProvider(_competition).future),
          isNull,
        );
      },
    );
  });

  group('filtre de couloir, stockage en échec', () {
    test('le choix vaut quand même, sans erreur', () async {
      local = _FailingStore();
      final c = container();
      c.listen(entryLaneFilterProvider(_competition), (_, _) {});
      await c.read(entryLaneFilterProvider(_competition).future);

      await c.read(entryLaneFilterProvider(_competition).notifier).select(3);

      expect(c.read(entryLaneFilterProvider(_competition)).value, 3);
    });
  });

  group('navigation', () {
    test('‹ › parcourt les séries ; faux aux bords', () async {
      final c = container();
      c.listen(entryNavigatorProvider(key), (_, _) {});
      await c.read(programmeProvider(_competition).future);
      int? current() =>
          c.read(entryNavigatorProvider(key)).value?.entry.heat.id;
      final editor = c.read(entryEditorProvider(key).notifier);

      expect(current(), 1);
      expect(editor.previousHeat(), isFalse);
      expect(editor.nextHeat(), isTrue);
      expect(editor.nextHeat(), isTrue);
      expect(current(), 3);
      expect(c.read(entryNavigatorProvider(key)).value?.position, (
        position: 3,
        total: 3,
      ));
      expect(editor.nextHeat(), isFalse);
      expect(editor.previousHeat(), isTrue);
      expect(current(), 2);
    });

    test('la série choisie survit à la relecture du programme', () {
      fakeAsync((async) {
        final c = container();
        c.listen(entryNavigatorProvider(key), (_, _) {});
        async.flushMicrotasks();
        c.read(entryEditorProvider(key).notifier).nextHeat();

        async.elapse(const Duration(seconds: 31));
        async.flushMicrotasks();

        verify(() => meetings.getProgramme(_competition)).called(2);
        expect(c.read(entryNavigatorProvider(key)).value?.entry.heat.id, 2);
      });
    });

    test('changer de série remet le pavé au premier chrono', () async {
      final c = container();
      final lanes = await lanesOf(c);
      final editor = c.read(entryEditorProvider(key).notifier)
        ..openLane(11)
        ..selectField(2)
        ..typeDigit(lanes.first, '4');

      editor.nextHeat();

      final state = c.read(entryEditorProvider(key));
      expect(state.field, 0);
      expect(state.replaceNext, isTrue);
      expect(state.openPlaceId, isNull);
    });
  });

  group('série lue', () {
    test('places et résultats ; le temps du juge arrive à la relecture, '
        'course en cours : résultats temporaires, toujours saisissables', () {
      fakeAsync((async) {
        heatResults = {
          111: const RaceResult(
            id: 911,
            seriesId: 10,
            entryId: 111,
            chronos: [4321, null, null],
          ),
        };
        final c = container();
        c.listen(entryLanesProvider(heatKey), (_, _) {});
        async.flushMicrotasks();
        verify(() => results.getHeatResults(10)).called(1);
        var lanes = c.read(entryLanesProvider(heatKey)).value!;
        expect([for (final l in lanes) l.lane.lane], [1, 2]);
        expect(lanes.first.result.chronos, [4321, null, null]);
        expect(lanes.first.editable, isTrue);

        heatResults = {
          111: const RaceResult(
            id: 911,
            seriesId: 10,
            entryId: 111,
            time: 4400,
          ),
        };
        async.elapse(entryRefresh);
        async.flushMicrotasks();

        lanes = c.read(entryLanesProvider(heatKey)).value!;
        expect(lanes.first.result.time, 4400);
        expect(lanes.first.validatedByJudge, isFalse);
        expect(lanes.first.editable, isTrue);
      });
    });

    test('une relecture en échec garde la série affichée', () {
      fakeAsync((async) {
        final c = container();
        c.listen(entryHeatProvider(heatKey), (_, _) {});
        async.flushMicrotasks();

        when(
          () => results.getHeatResults(any()),
        ).thenThrow(const NetworkException('hors ligne'));
        async.elapse(entryRefresh);
        async.flushMicrotasks();

        final state = c.read(entryHeatProvider(heatKey));
        expect(state.hasError, isTrue);
        expect(state.value?.heat.id, 1);
      });
    });

    test('une série absente du programme : introuvable', () async {
      final c = container();
      const missing = (competitionId: _competition, heatId: 99);
      c.listen(entryHeatProvider(missing), (_, _) {});
      await expectLater(
        c.read(entryHeatProvider(missing).future),
        throwsA(isA<NotFoundException>()),
      );
    });
  });

  group('saisie', () {
    test('les chiffres tapés, le temps manuel en direct', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier);

      for (final d in ['4', '3', '2', '1']) {
        editor.typeDigit(lane, d);
      }
      editor
        ..selectField(1)
        ..typeDigit(lane, '4')
        ..typeDigit(lane, '4')
        ..typeDigit(lane, '0')
        ..typeDigit(lane, '0')
        ..eraseDigit(lane)
        ..typeDigit(lane, '1');

      final digits = c.read(entryEditorProvider(key)).drafts[11]!;
      expect(digits, ['4321', '4401', '']);
      expect(draftManualTime(digits), (
        hundredths: 4361,
        rule: ManualTimeRule.average,
      ));
    });

    test('« Enregistrer et passer » met en file puis passe à la série '
        'suivante, sans attendre le réseau', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier);
      editor
        ..typeDigit(lane, '5')
        ..typeDigit(lane, '0')
        ..typeDigit(lane, '1')
        ..typeDigit(lane, '2');

      final result = await editor.saveAndNext(lane);

      expect(result, (outcome: EntrySaveOutcome.saved, moved: true));
      expect(outbox.added.single.where, (
        placeId: 11,
        seriesId: 10,
        entryId: 111,
        resultId: 911,
      ));
      // Le créneau et la course partent avec : l'envoi relit la course si le
      // site a déjà un temps (résultats temporaires ou validés).
      expect(outbox.added.single.run, (itemId: 7, heatId: 1));
      expect(
        outbox.added.single.change,
        const ResultChange(chronos: [5012, null, null]),
      );
      expect(c.read(entryEditorProvider(key)).drafts, isEmpty);
      expect(c.read(entryNavigatorProvider(key)).value?.entry.heat.id, 2);
      // La saisie en attente s'affiche par-dessus le site.
      final shown = c.read(entryLanesProvider(heatKey)).value!.first;
      expect(shown.result.chronos, [5012, null, null]);
      expect(shown.sendState, EntrySendState.pending);
    });

    test('après un enregistrement sans changer de série, le chiffre suivant '
        'remplace', () async {
      const lastKey = (competitionId: _competition, itemId: 7, heatId: 3);
      const lastHeat = (competitionId: _competition, heatId: 3);
      final c = container();
      c.listen(entryLanesProvider(lastHeat), (_, _) {});
      c.listen(entryEditorProvider(lastKey), (_, _) {});
      c.listen(entryNavigatorProvider(lastKey), (_, _) {});
      await c.read(entryHeatProvider(lastHeat).future);
      var lane = c.read(entryLanesProvider(lastHeat)).value!.single;
      final editor = c.read(entryEditorProvider(lastKey).notifier)
        ..typeDigit(lane, '5')
        ..typeDigit(lane, '0');

      expect(await editor.saveAndNext(lane), (
        outcome: EntrySaveOutcome.saved,
        moved: false,
      ));
      lane = c.read(entryLanesProvider(lastHeat)).value!.single;
      editor.typeDigit(lane, '7');

      expect(c.read(entryEditorProvider(lastKey)).drafts[31], ['7', '', '']);
    });

    test('rien de changé : rien en file, mais on passe', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;

      final result = await c
          .read(entryEditorProvider(key).notifier)
          .saveAndNext(lane);

      expect(result, (outcome: EntrySaveOutcome.unchanged, moved: true));
      expect(outbox.added, isEmpty);
    });

    test('un chrono invalide bloque l\'enregistrement et la série', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier);
      for (final d in ['6', '0', '0', '0']) {
        editor.typeDigit(lane, d);
      }

      final result = await editor.saveAndNext(lane);

      expect(result, (outcome: EntrySaveOutcome.invalid, moved: false));
      expect(outbox.added, isEmpty);
      expect(c.read(entryNavigatorProvider(key)).value?.entry.heat.id, 1);
    });

    test('vider un chrono le met en file vide', () async {
      heatResults = {
        111: const RaceResult(
          id: 911,
          seriesId: 10,
          entryId: 111,
          chronos: [4321, 4400, null],
        ),
      };
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier)
        ..selectField(1)
        ..clearField(lane);

      expect(await editor.saveChronos(lane), EntrySaveOutcome.saved);
      expect(
        outbox.added.single.change,
        const ResultChange(chronos: [4321, null, null]),
      );
    });

    test('déconnecté : rien en file, les chiffres restent', () async {
      outbox.failure = const AuthException('non connecté');
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier)
        ..typeDigit(lane, '5');

      final result = await editor.saveAndNext(lane);

      expect(result, (outcome: EntrySaveOutcome.notConnected, moved: false));
      expect(c.read(entryEditorProvider(key)).drafts[11], ['5', '', '']);
    });

    test(
      'pas enregistrée sur l\'appareil : en file quand même, on passe',
      () async {
        outbox.failure = const UnknownException('stockage');
        final c = container();
        final lane = (await lanesOf(c)).first;
        final editor = c.read(entryEditorProvider(key).notifier)
          ..typeDigit(lane, '5');

        final result = await editor.saveAndNext(lane);

        expect(result, (outcome: EntrySaveOutcome.notPersisted, moved: true));
        expect(outbox.added, hasLength(1));
        expect(c.read(entryEditorProvider(key)).drafts, isEmpty);
      },
    );

    test(
      'validé par le juge (course terminée) : ni chiffres ni envoi',
      () async {
        heatResults = {
          111: const RaceResult(
            id: 911,
            seriesId: 10,
            entryId: 111,
            time: 4400,
          ),
        };
        when(
          () => meetings.getProgramme(_competition),
        ).thenAnswer((_) async => _programme(firstStatus: RunStatus.finished));
        final c = container();
        final lane = (await lanesOf(c)).first;
        final editor = c.read(entryEditorProvider(key).notifier)
          ..typeDigit(lane, '5');

        expect(c.read(entryEditorProvider(key)).drafts, isEmpty);
        expect(await editor.forfeit(lane), EntrySaveOutcome.readOnly);
        expect(outbox.added, isEmpty);
        // Rien à enregistrer : la série suivante quand même.
        expect(await editor.saveAndNext(lane), (
          outcome: EntrySaveOutcome.readOnly,
          moved: true,
        ));
      },
    );

    test('résultats temporaires (temps du juge, course en cours) : DQ, '
        'forfait et chronos en file', () async {
      heatResults = {
        111: const RaceResult(id: 911, seriesId: 10, entryId: 111, time: 4400),
      };
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier);

      expect(await editor.disqualify(lane, '12'), EntrySaveOutcome.saved);
      expect(await editor.forfeit(lane), EntrySaveOutcome.saved);
      expect(await editor.cancelMark(lane), EntrySaveOutcome.saved);
      editor.typeDigit(lane, '5');
      expect(c.read(entryEditorProvider(key)).drafts, isNotEmpty);
      expect(outbox.added, hasLength(3));
    });

    test('DQ avec son code, forfait, annulation : en file', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier);

      expect(await editor.disqualify(lane, '  '), EntrySaveOutcome.missingCode);
      expect(await editor.disqualify(lane, ' 12 '), EntrySaveOutcome.saved);
      expect(await editor.forfeit(lane), EntrySaveOutcome.saved);
      expect(await editor.cancelMark(lane), EntrySaveOutcome.saved);

      expect(
        [for (final a in outbox.added) a.change],
        [
          const ResultChange(mark: ResultMark.disqualified, code: '12'),
          const ResultChange(mark: ResultMark.forfeit),
          const ResultChange(mark: ResultMark.ok),
        ],
      );
    });

    test('forfait : le pavé ne tape rien, et l’on passe sans rien '
        'enregistrer', () async {
      heatResults = {
        111: const RaceResult(
          id: 911,
          seriesId: 10,
          entryId: 111,
          status: statusForfeit,
        ),
      };
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier)
        ..typeDigit(lane, '5')
        ..clearField(lane);

      expect(c.read(entryEditorProvider(key)).drafts, isEmpty);
      expect(await editor.saveAndNext(lane), (
        outcome: EntrySaveOutcome.unchanged,
        moved: true,
      ));
      expect(outbox.added, isEmpty);
    });

    test('forfait : des chiffres tapés avant ne partent pas, et l’écran le '
        'dit une fois', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier)
        ..typeDigit(lane, '5');
      // Le forfait posé ailleurs, lu à la relecture suivante.
      final forfeited = lane.copyWith(
        result: lane.result.copyWith(status: statusForfeit),
      );

      expect(await editor.saveAndNext(forfeited), (
        outcome: EntrySaveOutcome.forfeit,
        moved: false,
      ));
      expect(outbox.added, isEmpty);
      expect(c.read(entryEditorProvider(key)).drafts, isEmpty);
      expect(await editor.saveAndNext(forfeited), (
        outcome: EntrySaveOutcome.unchanged,
        moved: true,
      ));
    });

    test('poser le forfait écarte les chiffres tapés du couloir', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier)
        ..typeDigit(lane, '5');

      expect(await editor.forfeit(lane), EntrySaveOutcome.saved);

      expect(c.read(entryEditorProvider(key)).drafts, isEmpty);
      final shown = c.read(entryLanesProvider(heatKey)).value!.first;
      expect(laneActions(shown), [EntryLaneAction.cancelForfeit]);
      expect(await editor.cancelMark(shown), EntrySaveOutcome.saved);
    });

    test('DQ : les chronos restent modifiables', () async {
      heatResults = {
        111: const RaceResult(
          id: 911,
          seriesId: 10,
          entryId: 111,
          status: statusDisqualified,
          complement: '12',
        ),
      };
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier)
        ..typeDigit(lane, '5');

      expect(await editor.saveChronos(lane), EntrySaveOutcome.saved);
      expect(
        outbox.added.single.change,
        const ResultChange(chronos: [5, null, null]),
      );
    });

    test('depuis « Tous » : enregistrer ramène à la liste', () async {
      final c = container();
      final lane = (await lanesOf(c)).first;
      final editor = c.read(entryEditorProvider(key).notifier)
        ..openLane(11)
        ..typeDigit(lane, '5');

      expect(await editor.saveAndClose(lane), EntrySaveOutcome.saved);
      expect(c.read(entryEditorProvider(key)).openPlaceId, isNull);
      expect(c.read(entryNavigatorProvider(key)).value?.entry.heat.id, 1);
    });
  });
}
