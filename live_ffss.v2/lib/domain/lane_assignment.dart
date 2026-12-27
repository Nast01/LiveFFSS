import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:live_ffss_v2/domain/heat.dart';

part 'lane_assignment.freezed.dart';

/// Résultat d'une place, comme `Performance` dans FFSSCompetition V3. [time]
/// est le libellé publié par FFSS, [timeHundredths] sa valeur, qui sert à
/// calculer la place dans la série ([heatPlaces]).
@freezed
abstract class Performance with _$Performance {
  const Performance._();

  const factory Performance({
    String? time,
    String? statusLabel,
    int? timeHundredths,

    /// Le code de disqualification, affiché à côté de « DQ ».
    String? disqualificationCode,
    @Default(false) bool isDisqualified,
    @Default(false) bool isRecord,
    @Default(false) bool isNationalRecord,
  }) = _Performance;

  /// Un statut absent vaut `OK` : FFSS ne le sert qu'en cas d'anomalie.
  bool get isOk {
    final status = statusLabel?.trim();
    return status == null || status.isEmpty || status.toUpperCase() == 'OK';
  }

  /// Un temps à afficher : un libellé qui vaut plus de zéro. FFSS sert
  /// `00'00"00` sur une place sans temps.
  bool get hasTime {
    final hundredths = timeHundredths;
    if (hundredths != null) return hundredths > 0;
    final text = time?.trim();
    return text != null && text.isNotEmpty;
  }

  /// Une DQ explicite : le drapeau du site, ou son libellé (« DQ »). Le
  /// statut 3 « F/DQ » n'en est pas une : le site le pose quand `statut` a
  /// été omis à l'écriture.
  bool get isExplicitDisqualification {
    if (isDisqualified) return true;
    final status = statusLabel?.trim().toUpperCase();
    return status == 'DQ' || status == 'DSQ';
  }

  /// Un forfait explicite lu sur le résultat (« Forfait »).
  bool get isExplicitForfeit => statusLabel?.trim().toUpperCase() == 'FORFAIT';
}

/// Une place (un couloir) d'une course.
@freezed
abstract class LaneAssignment with _$LaneAssignment {
  const LaneAssignment._();

  const factory LaneAssignment({
    /// Id FFSS de la place.
    required int id,
    required int lane,
    @Default(<String>[]) List<String> athletes,
    @Default('') String club,
    String? category,

    /// Nul quand la place ne le dit pas (`isForfait` absent) : seul le
    /// forfait lu compte, l'affichage le prend pour « pas forfait ».
    bool? forfeit,
    @Default(false) bool isRelay,
    Performance? performance,

    /// Ids FFSS du résultat et de l'engagement : de quoi écrire le résultat.
    int? resultId,
    int? entryId,
  }) = _LaneAssignment;

  bool get isEmpty => athletes.isEmpty;
}

/// Les places occupées de [heat], dans l'ordre des couloirs. [lanes] est
/// indexé par id de place ; une place jamais lue ou vide n'apparaît pas.
List<LaneAssignment> lanesOfHeat(Heat heat, Map<int, LaneAssignment?> lanes) =>
    [
      for (final id in heat.placeIds)
        if (lanes[id] case final lane? when !lane.isEmpty) lane,
    ]..sort((a, b) => a.lane.compareTo(b.lane));

/// Vrai dès qu'une place de [heat] a été lue, même vide : tant qu'aucune ne
/// l'est (lecture en cours ou en échec), rien ne dit que la série est sans
/// résultat. Une série sans place n'a rien à attendre.
bool lanesRead(Heat heat, Map<int, LaneAssignment?> lanes) =>
    heat.placeIds.isEmpty || heat.placeIds.any(lanes.containsKey);

/// La place de chaque nageur dans sa série (id de la place → place), calculée
/// sur les temps de la série : FFSS publie un rang par catégorie, alors qu'une
/// série mêle souvent plusieurs catégories. Un ex aequo partage la place et
/// saute la suivante (1, 2, 2, 4). Sans temps, disqualifié ou avec un statut
/// autre que OK : pas de place.
Map<int, int> heatPlaces(Iterable<LaneAssignment> lanes) {
  final timed = [
    for (final lane in lanes)
      if (lane.performance case Performance(
        :final timeHundredths?,
        isOk: true,
        isDisqualified: false,
      ))
        (id: lane.id, time: timeHundredths),
  ]..sort((a, b) => a.time.compareTo(b.time));
  final places = <int, int>{};
  for (var i = 0; i < timed.length; i++) {
    final tie = i > 0 && timed[i].time == timed[i - 1].time;
    places[timed[i].id] = tie ? places[timed[i - 1].id]! : i + 1;
  }
  return places;
}
