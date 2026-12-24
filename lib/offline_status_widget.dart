import 'package:flutter/material.dart';

import 'connectivity_service.dart';

class OfflineStatusWidget extends StatelessWidget {
  const OfflineStatusWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ConnectivityService.instance,
      builder: (context, _) {
        if (!ConnectivityService.instance.isOffline) {
          return const SizedBox.shrink();
        }
        return Material(
          color: const Color(0xFFFFF3CD),
          child: SafeArea(
            bottom: false,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
              child: const Row(
                children: [
                  Icon(Icons.cloud_off_rounded, size: 18, color: Color(0xFF795500)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Offline mode: local safety features remain available. Online services may be limited.',
                      style: TextStyle(
                        color: Color(0xFF5D4400),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
