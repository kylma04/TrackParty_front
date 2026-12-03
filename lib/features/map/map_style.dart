/// Fond de carte « nuit TrackParty » (mode sombre) : bleu nuit teinté indigo,
/// routes discrètes, eau très sombre — les marqueurs colorés des événements
/// ressortent. Les noms de rues, quartiers et lieux (POI) restent affichés,
/// en ton atténué, pour garder une carte lisible pour s'orienter.
const String kTrackPartyNightMapStyle = '''
[
  {"elementType": "geometry", "stylers": [{"color": "#151A2E"}]},
  {"elementType": "labels.text.fill", "stylers": [{"color": "#8A90B8"}]},
  {"elementType": "labels.text.stroke", "stylers": [{"color": "#0E1222"}]},
  {"elementType": "labels.icon", "stylers": [{"saturation": -60}, {"lightness": -25}]},
  {"featureType": "administrative", "elementType": "geometry.stroke", "stylers": [{"color": "#2C3358"}]},
  {"featureType": "administrative.neighborhood", "elementType": "labels.text.fill", "stylers": [{"color": "#A7ADD6"}]},
  {"featureType": "administrative.locality", "elementType": "labels.text.fill", "stylers": [{"color": "#C4C8EA"}]},
  {"featureType": "landscape.man_made", "elementType": "geometry", "stylers": [{"color": "#181E34"}]},
  {"featureType": "landscape.natural", "elementType": "geometry", "stylers": [{"color": "#141A2C"}]},
  {"featureType": "poi", "elementType": "geometry", "stylers": [{"color": "#1B2140"}]},
  {"featureType": "poi", "elementType": "labels.text.fill", "stylers": [{"color": "#7D84AE"}]},
  {"featureType": "poi.park", "elementType": "geometry", "stylers": [{"color": "#142a2a"}]},
  {"featureType": "poi.park", "elementType": "labels.text.fill", "stylers": [{"color": "#5E8C7E"}]},
  {"featureType": "road", "elementType": "geometry", "stylers": [{"color": "#262D4F"}]},
  {"featureType": "road", "elementType": "geometry.stroke", "stylers": [{"color": "#1A1F38"}]},
  {"featureType": "road", "elementType": "labels.text.fill", "stylers": [{"color": "#9096BF"}]},
  {"featureType": "road.arterial", "elementType": "geometry", "stylers": [{"color": "#2D3560"}]},
  {"featureType": "road.highway", "elementType": "geometry", "stylers": [{"color": "#3A3F7A"}]},
  {"featureType": "road.highway", "elementType": "geometry.stroke", "stylers": [{"color": "#22264A"}]},
  {"featureType": "road.highway", "elementType": "labels.text.fill", "stylers": [{"color": "#B5BAE6"}]},
  {"featureType": "transit", "elementType": "geometry", "stylers": [{"color": "#1F2545"}]},
  {"featureType": "transit.station", "elementType": "labels.text.fill", "stylers": [{"color": "#8A90B8"}]},
  {"featureType": "water", "elementType": "geometry", "stylers": [{"color": "#0A0F1F"}]},
  {"featureType": "water", "elementType": "labels.text.fill", "stylers": [{"color": "#4A5486"}]}
]
''';
