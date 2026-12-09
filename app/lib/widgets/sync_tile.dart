import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/vtop_providers.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';

/// "Sync everything": attendance, timetable, marks, exams, grades and the rest. The work
/// belongs to the app, not to this tile, so it carries on if you leave the screen.
class SyncTile extends ConsumerWidget {
  const SyncTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = AppPalette.of(context);
    final accent = Theme.of(context).colorScheme.primary;
    final sync = ref.watch(dashboardProvider);
    final at = sync.lastSynced;
    final saved = at == null ? 'never synced' : StorageService.formatLastSynced(at);
    final failed = !sync.isSyncing && (sync.error != null || sync.isOffline);
    final line = sync.isSyncing
        ? 'Syncing in the background. You can keep using the app.'
        : failed
            ? 'Could not sync · showing data from $saved'
            : (at == null ? 'Not synced yet' : 'Last synced: $saved');
    return Material(
      color: p.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: sync.isSyncing
            ? null
            : () {
                HapticFeedback.selectionClick();
                ref.read(dashboardProvider.notifier).syncAll(isUserInitiated: true);
              },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: failed ? p.orange.withValues(alpha: 0.6) : p.line)),
          child: Row(children: [
            SizedBox(
              width: 26,
              height: 26,
              child: sync.isSyncing
                  ? CircularProgressIndicator(strokeWidth: 2.6, color: accent)
                  : Icon(failed ? Icons.sync_problem_rounded : Icons.sync_rounded, color: failed ? p.orange : accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Sync everything', style: GoogleFonts.bricolageGrotesque(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink)),
                const SizedBox(height: 2),
                Text(line, style: GoogleFonts.dmSans(fontSize: 12, fontWeight: FontWeight.w600, color: p.inkMuted)),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
