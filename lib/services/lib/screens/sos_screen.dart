
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/firestore_service.dart';
import '../services/email_service.dart';

class SosScreen extends StatefulWidget {
  final String? rideId;
  final bool autoTriggered;
  final double impactMagnitude;

  const SosScreen({
    super.key,
    this.rideId,
    this.autoTriggered = false,
    this.impactMagnitude = 0,
  });

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  bool _sending = false;
  bool _sent = false;

  int _emailsSent = 0;
  String _message = 'Ready to send emergency alert';

  Future<void> _sendAlert() async {
    if (_sending || _sent) return;

    setState(() {
      _sending = true;
      _message = 'Getting your location...';
    });

    try {
      // Step 1: Check GPS permission
      bool serviceEnabled =
          await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        throw Exception('Please enable GPS location.');
      }

      LocationPermission permission =
          await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission not granted.');
      }

      // Step 2: Get current location
      Position pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;

      setState(() {
        _message = 'Saving emergency alert...';
      });

      // Step 3: Save alert to Firestore
      await FirestoreService.raiseAlert(
        rideId: widget.rideId ?? 'manual',
        lat: pos.latitude,
        lng: pos.longitude,
        triggeredAt: DateTime.now(),
        type: widget.autoTriggered
            ? 'auto_crash'
            : 'manual_sos',
        severity: widget.impactMagnitude > 40
            ? 'high'
            : 'medium',
      );

      // Step 4: Get rider details
      final riderName =
          await FirestoreService.getRiderName();

      final contacts =
          await FirestoreService.getContactsForAlert();

      int sent = 0;

      // Step 5: Send email to emergency contacts
      for (final contact in contacts) {
        if (contact.email == null ||
            contact.email!.isEmpty) {
          continue;
        }

        try {
          final success = await EmailService.sendSosAlert(
            riderName: riderName,
            contactName: contact.name,
            contactEmail: contact.email!,
            lat: pos.latitude,
            lng: pos.longitude,
            alertType: widget.autoTriggered
                ? 'auto_crash'
                : 'manual_sos',
          );

          if (success) sent++;
        } catch (emailError) {
          debugPrint('Email error: $emailError');
        }
      }

      if (!mounted) return;

      setState(() {
        _sent = true;
        _emailsSent = sent;
        _message = 'Emergency alert processed successfully.';
      });

    } catch (e) {
      if (!mounted) return;

      setState(() {
        _sent = false;
        _message = 'Alert failed: $e';
      });

      debugPrint('SOS Error: $e');

    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency SOS'),
        centerTitle: true,
      ),

      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),

          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.emergency,
                size: 90,
                color: Colors.red,
              ),

              const SizedBox(height: 20),

              Text(
                widget.autoTriggered
                    ? 'Possible Crash Detected!'
                    : 'Emergency SOS',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 15),

              Text(
                _message,
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 20),

              if (_sending)
                const CircularProgressIndicator(),

              if (_sent) ...[
                const Icon(
                  Icons.check_circle,
                  color: Colors.green,
                  size: 50,
                ),

                const SizedBox(height: 10),

                Text(
                  'Emails sent: $_emailsSent',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],

              const SizedBox(height: 25),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _sending || _sent
                      ? null
                      : _sendAlert,

                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      vertical: 18,
                    ),
                  ),

                  child: Text(
                    _sending
                        ? 'Sending Alert...'
                        : _sent
                            ? 'Alert Processed'
                            : 'SEND SOS ALERT',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
