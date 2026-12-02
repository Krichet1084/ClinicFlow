/// Sample clinic directory written to Firestore by the staff setup screen.
///
/// The names are made up; the locations are real Ottawa neighbourhoods.
/// Riverside Family Clinic is the one that runs ClinicFlow's live queue.
/// Replace these with real clinics before using ClinicFlow with the public.
library;

const List<Map<String, Object?>> kSampleClinics = <Map<String, Object?>>[
  <String, Object?>{
    'id': 'riverside', 'name': 'Riverside Family Clinic', 'area': 'Old Ottawa East',
    'street': 'Main St near Clegg St', 'phone': '613-555-0142', 'lat': 45.4065, 'lon': -75.6790,
    'live': true, 'services': <String>['Walk-in', 'Family medicine', 'Prescription renewals'],
    'hours': <String, Object?>{'mon': <int>[8, 18], 'tue': <int>[8, 18], 'wed': <int>[8, 18], 'thu': <int>[8, 18], 'fri': <int>[8, 18], 'sat': <int>[9, 14]},
  },
  <String, Object?>{
    'id': 'laurier', 'name': 'Laurier Lane Clinic', 'area': 'Centretown',
    'street': 'Bank St near Laurier Ave', 'phone': '613-555-0117', 'lat': 45.4180, 'lon': -75.6985,
    'live': false, 'services': <String>['Walk-in', 'Travel health'],
    'hours': <String, Object?>{'mon': <int>[7, 19], 'tue': <int>[7, 19], 'wed': <int>[7, 19], 'thu': <int>[7, 19], 'fri': <int>[7, 19], 'sat': <int>[9, 15]},
  },
  <String, Object?>{
    'id': 'market', 'name': 'Market Square Health', 'area': 'ByWard Market',
    'street': 'Dalhousie St', 'phone': '613-555-0128', 'lat': 45.4300, 'lon': -75.6905,
    'live': false, 'services': <String>['Walk-in', 'Vaccines', 'Sexual health'],
    'hours': <String, Object?>{'sun': <int>[10, 16], 'mon': <int>[8, 20], 'tue': <int>[8, 20], 'wed': <int>[8, 20], 'thu': <int>[8, 20], 'fri': <int>[8, 20], 'sat': <int>[10, 16]},
  },
  <String, Object?>{
    'id': 'glebe', 'name': 'Glebe Garden Medical', 'area': 'The Glebe',
    'street': 'Bank St at Fifth Ave', 'phone': '613-555-0163', 'lat': 45.4010, 'lon': -75.6880,
    'live': false, 'services': <String>['Family medicine', 'Pediatrics'],
    'hours': <String, Object?>{'mon': <int>[8, 17], 'tue': <int>[8, 17], 'wed': <int>[8, 17], 'thu': <int>[8, 17], 'fri': <int>[8, 16]},
  },
  <String, Object?>{
    'id': 'hinton', 'name': 'Hintonburg Health Hub', 'area': 'Hintonburg',
    'street': 'Wellington St W', 'phone': '613-555-0179', 'lat': 45.4030, 'lon': -75.7280,
    'live': false, 'services': <String>['Walk-in', 'Mental health'],
    'hours': <String, Object?>{'mon': <int>[9, 18], 'tue': <int>[9, 18], 'wed': <int>[9, 18], 'thu': <int>[9, 18], 'fri': <int>[9, 18], 'sat': <int>[10, 14]},
  },
  <String, Object?>{
    'id': 'westboro', 'name': 'Westboro Beach Clinic', 'area': 'Westboro',
    'street': 'Richmond Rd', 'phone': '613-555-0184', 'lat': 45.3890, 'lon': -75.7560,
    'live': false, 'services': <String>['Family medicine', 'Physiotherapy'],
    'hours': <String, Object?>{'mon': <int>[8, 17], 'tue': <int>[8, 17], 'wed': <int>[8, 17], 'thu': <int>[8, 17], 'fri': <int>[8, 17], 'sat': <int>[9, 13]},
  },
  <String, Object?>{
    'id': 'beechwood', 'name': 'Beechwood Family Practice', 'area': 'Vanier',
    'street': 'Montreal Rd', 'phone': '613-555-0136', 'lat': 45.4375, 'lon': -75.6600,
    'live': false, 'services': <String>['Walk-in', 'Family medicine', 'Services in French'],
    'hours': <String, Object?>{'mon': <int>[8, 18], 'tue': <int>[8, 18], 'wed': <int>[8, 18], 'thu': <int>[8, 18], 'fri': <int>[8, 18]},
  },
  <String, Object?>{
    'id': 'altavista', 'name': 'Alta Vista Care Centre', 'area': 'Alta Vista',
    'street': 'Smyth Rd', 'phone': '613-555-0151', 'lat': 45.3920, 'lon': -75.6570,
    'live': false, 'services': <String>['Family medicine', 'Seniors care'],
    'hours': <String, Object?>{'mon': <int>[9, 17], 'tue': <int>[9, 17], 'wed': <int>[9, 17], 'thu': <int>[9, 17], 'fri': <int>[9, 17]},
  },
  <String, Object?>{
    'id': 'merivale', 'name': 'Merivale Medical Arts', 'area': 'Nepean',
    'street': 'Merivale Rd', 'phone': '613-555-0195', 'lat': 45.3510, 'lon': -75.7330,
    'live': false, 'services': <String>['Walk-in', 'Lab tests'],
    'hours': <String, Object?>{'sun': <int>[10, 15], 'mon': <int>[8, 20], 'tue': <int>[8, 20], 'wed': <int>[8, 20], 'thu': <int>[8, 20], 'fri': <int>[8, 20], 'sat': <int>[9, 16]},
  },
  <String, Object?>{
    'id': 'kanata', 'name': 'Kanata Hills Medical', 'area': 'Kanata',
    'street': 'Terry Fox Dr', 'phone': '613-555-0107', 'lat': 45.3090, 'lon': -75.9050,
    'live': false, 'services': <String>['Walk-in', 'Family medicine'],
    'hours': <String, Object?>{'mon': <int>[8, 19], 'tue': <int>[8, 19], 'wed': <int>[8, 19], 'thu': <int>[8, 19], 'fri': <int>[8, 19], 'sat': <int>[9, 14]},
  },
  <String, Object?>{
    'id': 'orleans', 'name': 'Orléans Pines Clinic', 'area': 'Orléans',
    'street': 'St. Joseph Blvd', 'phone': '613-555-0122', 'lat': 45.4720, 'lon': -75.5180,
    'live': false, 'services': <String>['Walk-in', 'Services in French', 'Pediatrics'],
    'hours': <String, Object?>{'sun': <int>[10, 15], 'mon': <int>[8, 19], 'tue': <int>[8, 19], 'wed': <int>[8, 19], 'thu': <int>[8, 19], 'fri': <int>[8, 19], 'sat': <int>[9, 15]},
  },
  <String, Object?>{
    'id': 'barrhaven', 'name': 'Barrhaven Commons Clinic', 'area': 'Barrhaven',
    'street': 'Strandherd Dr', 'phone': '613-555-0170', 'lat': 45.2740, 'lon': -75.7380,
    'live': false, 'services': <String>['Family medicine', 'Walk-in'],
    'hours': <String, Object?>{'mon': <int>[8, 18], 'tue': <int>[8, 18], 'wed': <int>[8, 18], 'thu': <int>[8, 18], 'fri': <int>[8, 18], 'sat': <int>[9, 13]},
  },
];

/// "Clinics near" choices on the map: [id, label, latitude, longitude].
const List<({String id, String label, double lat, double lon})> kNearbyPlaces =
    <({String id, String label, double lat, double lon})>[
  (id: 'uottawa', label: 'uOttawa campus', lat: 45.4231, lon: -75.6831),
  (id: 'downtown', label: 'Downtown', lat: 45.4215, lon: -75.6972),
  (id: 'westboro', label: 'Westboro', lat: 45.3920, lon: -75.7550),
  (id: 'kanata', label: 'Kanata', lat: 45.3088, lon: -75.8987),
  (id: 'orleans', label: 'Orléans', lat: 45.4700, lon: -75.5150),
  (id: 'barrhaven', label: 'Barrhaven', lat: 45.2760, lon: -75.7350),
];
