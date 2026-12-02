import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/sample_clinics.dart';
import '../../models/models.dart';
import '../../services/api.dart';
import '../../services/queue_logic.dart';
import '../../widgets/common.dart';
import 'booking_screen.dart';

/// Map of nearby Ottawa clinics, sorted by distance, with booking.
class ClinicsScreen extends StatefulWidget {
  const ClinicsScreen({
    super.key,
    required this.user,
    required this.onCheckIn,
    required this.onBooked,
  });

  final AppUser user;

  /// Switch to the Check in tab.
  final VoidCallback onCheckIn;

  /// Switch to My visits after a booking.
  final VoidCallback onBooked;

  @override
  State<ClinicsScreen> createState() => _ClinicsScreenState();
}

class _ClinicsScreenState extends State<ClinicsScreen> {
  late final Stream<List<DirectoryClinic>> _directory = Api.watchDirectory();
  final MapController _map = MapController();
  String _nearId = kNearbyPlaces.first.id;
  String? _selectedId;
  bool _mapReady = false;

  ({String id, String label, double lat, double lon}) get _near =>
      kNearbyPlaces.firstWhere((p) => p.id == _nearId, orElse: () => kNearbyPlaces.first);

  /// Straight-line distance in km (haversine).
  double _km(DirectoryClinic c) {
    const r = 6371.0;
    final p = _near;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(c.lat - p.lat), dLon = rad(c.lon - p.lon);
    final a = math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(p.lat)) * math.cos(rad(c.lat)) * math.pow(math.sin(dLon / 2), 2);
    return 2 * r * math.asin(math.sqrt(a.toDouble()));
  }

  void _moveTo(double lat, double lon) {
    if (!_mapReady) return;
    _map.move(LatLng(lat, lon), math.max(_map.camera.zoom, 13));
  }

  void _zoom(double by) {
    if (!_mapReady) return;
    _map.move(_map.camera.center, (_map.camera.zoom + by).clamp(9, 18).toDouble());
  }

  void _select(DirectoryClinic c, {bool move = true}) {
    setState(() => _selectedId = c.id);
    if (move) _moveTo(c.lat, c.lon);
  }

  Future<void> _book(DirectoryClinic c) async {
    final booked = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(builder: (_) => BookingScreen(user: widget.user, clinic: c)),
    );
    if (booked == true && mounted) widget.onBooked();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Find a clinic')),
      body: SafeArea(
        child: StreamBuilder<List<DirectoryClinic>>(
          stream: _directory,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const ErrorView(
                icon: Icons.cloud_off,
                message: 'Could not load clinics. Check your connection and try again.',
              );
            }
            final all = snapshot.data;
            if (all == null) return const Center(child: CircularProgressIndicator());
            if (all.isEmpty) {
              return const ErrorView(
                icon: Icons.place_outlined,
                message: 'No clinics are listed yet. Clinic staff add them when they set up ClinicFlow.',
              );
            }
            final sorted = <({DirectoryClinic c, double km})>[
              for (final c in all) (c: c, km: _km(c)),
            ]..sort((a, b) => a.km.compareTo(b.km));
            final selected = sorted.firstWhere(
              (x) => x.c.id == _selectedId,
              orElse: () => sorted.first,
            );
            return PageBody(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: <Widget>[
                  _nearPicker(context),
                  const SizedBox(height: 12),
                  _mapBox(context, sorted.map((x) => x.c).toList(), selected.c),
                  const SizedBox(height: 12),
                  _ClinicCard(
                    clinic: selected.c,
                    km: selected.km,
                    onBook: () => _book(selected.c),
                    onCheckIn: widget.onCheckIn,
                  ),
                  const SizedBox(height: 20),
                  Text('All clinics by distance', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  for (final x in sorted)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _ClinicRow(
                        clinic: x.c,
                        km: x.km,
                        selected: x.c.id == selected.c.id,
                        onTap: () => _select(x.c),
                      ),
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Sample clinics with made-up names, placed in real Ottawa neighbourhoods.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _nearPicker(BuildContext context) {
    return Row(
      children: <Widget>[
        Text('Clinics near', style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<String>(
            value: _nearId,
            isExpanded: true,
            decoration: const InputDecoration(
              isDense: true,
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            items: <DropdownMenuItem<String>>[
              for (final p in kNearbyPlaces) DropdownMenuItem<String>(value: p.id, child: Text(p.label)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _nearId = v;
                _selectedId = null;
              });
              _moveTo(_near.lat, _near.lon);
            },
          ),
        ),
      ],
    );
  }

  Widget _mapBox(BuildContext context, List<DirectoryClinic> clinics, DirectoryClinic selected) {
    final scheme = Theme.of(context).colorScheme;
    final near = _near;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 280,
        child: Stack(
          children: <Widget>[
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: LatLng(near.lat, near.lon),
                initialZoom: 12.5,
                minZoom: 9,
                maxZoom: 18,
                onMapReady: () => _mapReady = true,
              ),
              children: <Widget>[
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'ca.clinicflow.app',
                ),
                MarkerLayer(
                  markers: <Marker>[
                    Marker(
                      point: LatLng(near.lat, near.lon),
                      width: 22,
                      height: 22,
                      child: Container(
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                      ),
                    ),
                    for (final c in clinics)
                      Marker(
                        point: LatLng(c.lat, c.lon),
                        width: 44,
                        height: 44,
                        alignment: Alignment.topCenter,
                        child: Semantics(
                          button: true,
                          label: c.name,
                          child: GestureDetector(
                            onTap: () => _select(c, move: false),
                            child: Icon(
                              Icons.location_on,
                              size: c.id == selected.id ? 44 : 36,
                              color: c.id == selected.id ? scheme.error : scheme.primary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                SimpleAttributionWidget(source: const Text('OpenStreetMap contributors')),
              ],
            ),
            Positioned(
              right: 8,
              top: 8,
              child: Column(
                children: <Widget>[
                  _MapButton(icon: Icons.add, tooltip: 'Zoom in', onTap: () => _zoom(1)),
                  const SizedBox(height: 6),
                  _MapButton(icon: Icons.remove, tooltip: 'Zoom out', onTap: () => _zoom(-1)),
                  const SizedBox(height: 6),
                  _MapButton(
                    icon: Icons.my_location,
                    tooltip: 'Back to ${near.label}',
                    onTap: () => _moveTo(near.lat, near.lon),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.tooltip, required this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(icon, size: 20),
      ),
    );
  }
}

class _ClinicCard extends StatelessWidget {
  const _ClinicCard({
    required this.clinic,
    required this.km,
    required this.onBook,
    required this.onCheckIn,
  });

  final DirectoryClinic clinic;
  final double km;
  final VoidCallback onBook;
  final VoidCallback onCheckIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final info = openInfo(clinic, DateTime.now());
    return AppCard(
      color: scheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(clinic.name, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          Text(
            '${clinic.area}, ${km.toStringAsFixed(1)} km away',
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              _Tag(text: info.text, highlight: info.open),
              if (clinic.live) const _Tag(text: 'ClinicFlow check-in', highlight: true),
              if (clinic.live) _LiveWait(clinicId: clinic.id),
            ],
          ),
          const SizedBox(height: 10),
          Text('${clinic.street}. Phone ${clinic.phone}'),
          if (clinic.services.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                clinic.services.join(', '),
                style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              FilledButton.icon(
                onPressed: onBook,
                icon: const Icon(Icons.event_available),
                label: const Text('Book appointment'),
              ),
              if (clinic.live)
                OutlinedButton(onPressed: onCheckIn, child: const Text('Check in')),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Live: 4 waiting, about 48 min" from the clinic's public summary.
class _LiveWait extends StatefulWidget {
  const _LiveWait({required this.clinicId});

  final String clinicId;

  @override
  State<_LiveWait> createState() => _LiveWaitState();
}

class _LiveWaitState extends State<_LiveWait> {
  late Stream<Clinic?> _stream = Api.watchClinic(widget.clinicId);

  @override
  void didUpdateWidget(covariant _LiveWait oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clinicId != widget.clinicId) _stream = Api.watchClinic(widget.clinicId);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Clinic?>(
      stream: _stream,
      builder: (context, snapshot) {
        final c = snapshot.data;
        if (c == null) return const SizedBox.shrink();
        if (!c.isOpen) return const _Tag(text: 'Online check-in closed');
        final waiting = c.waitingCount ?? 0;
        final wait = c.newArrivalWait ?? 0;
        return _Tag(text: waiting == 0 ? 'Live: no one waiting' : 'Live: $waiting waiting, about $wait min');
      },
    );
  }
}

class _ClinicRow extends StatelessWidget {
  const _ClinicRow({
    required this.clinic,
    required this.km,
    required this.selected,
    required this.onTap,
  });

  final DirectoryClinic clinic;
  final double km;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final open = openInfo(clinic, DateTime.now()).open;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? scheme.error : scheme.outlineVariant,
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(clinic.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                      '${clinic.area}. ${open ? 'Open now' : 'Closed now'}',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              Text(
                '${km.toStringAsFixed(1)} km',
                style: TextStyle(fontWeight: FontWeight.w700, color: scheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, this.highlight = false});

  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? scheme.primaryContainer : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: theme.textTheme.labelMedium?.copyWith(
          color: highlight ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
