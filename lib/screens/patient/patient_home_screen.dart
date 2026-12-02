import 'package:flutter/material.dart';

import '../../models/models.dart';
import 'check_in_screen.dart';
import 'clinics_screen.dart';
import 'queue_status_screen.dart';
import 'visits_screen.dart';

/// The patient app: Check in (or the live queue while checked in),
/// Clinics (map + booking) and My visits.
class PatientHomeScreen extends StatefulWidget {
  const PatientHomeScreen({super.key, required this.user});

  final AppUser user;

  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> {
  int _tab = 0;

  void _go(int index) {
    if (mounted && index != _tab) setState(() => _tab = index);
  }

  Widget _checkInTab() {
    final user = widget.user;
    final clinicId = user.activeClinicId;
    final entryId = user.activeEntryId;
    if (clinicId != null && entryId != null) {
      return QueueStatusScreen(
        key: ValueKey<String>('$clinicId/$entryId'),
        user: user,
        clinicId: clinicId,
        entryId: entryId,
      );
    }
    return CheckInScreen(user: user, onFindClinic: () => _go(1));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeBottom: true,
            child: IndexedStack(
              index: _tab,
              children: <Widget>[
                _checkInTab(),
                ClinicsScreen(
                  user: widget.user,
                  onCheckIn: () => _go(0),
                  onBooked: () => _go(2),
                ),
                VisitsScreen(
                  user: widget.user,
                  onFindClinic: () => _go(1),
                  onCheckIn: () => _go(0),
                ),
              ],
            ),
          ),
        ),
        NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _go,
          destinations: const <NavigationDestination>[
            NavigationDestination(
              icon: Icon(Icons.qr_code_scanner),
              label: 'Check in',
            ),
            NavigationDestination(
              icon: Icon(Icons.place_outlined),
              selectedIcon: Icon(Icons.place),
              label: 'Clinics',
            ),
            NavigationDestination(
              icon: Icon(Icons.event_outlined),
              selectedIcon: Icon(Icons.event),
              label: 'My visits',
            ),
          ],
        ),
      ],
    );
  }
}
