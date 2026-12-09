import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../services/storage_service.dart';
import '../theme/app_theme.dart';

/// True after VTOP could not be reached, until a request succeeds again.
final vtopUnreachable = ValueNotifier<bool>(false);

/// One quiet line saying that what is on screen is the saved copy, and from when.
class OfflineNote extends StatelessWidget {
  /// The cache the visible tab is drawn from.
  final String cacheKey;
  const OfflineNote({super.key, required this.cacheKey});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return ValueListenableBuilder<bool>(
      valueListenable: vtopUnreachable,
      builder: (context, offline, _) => AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: !offline
            ? const SizedBox(width: double.infinity)
            : FutureBuilder<DateTime?>(
                future: StorageService.getLastSynced(cacheKey),
                builder: (context, snap) {
                  final at = snap.data;
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(20, 2, 20, 2),
                    child: Row(children: [
                      Icon(Icons.cloud_off_rounded, size: 14, color: p.orange),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          at == null ? "Can't reach VTOP right now" : 'VTOP unreachable · saved ${_when(at)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.dmSans(fontSize: 11.5, fontWeight: FontWeight.w700, color: p.inkMuted),
                        ),
                      ),
                    ]),
                  );
                },
              ),
      ),
    );
  }

  static String _when(DateTime at) {
    final text = StorageService.formatLastSynced(at);
    return text.startsWith('Today') || text == 'Just now' ? text.toLowerCase().replaceFirst('today,', 'today at') : text;
  }
}
