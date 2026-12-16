import 'dart:async';
import 'dart:ui';

import 'package:another_iptv_player/services/match_reminders.dart';
import 'package:another_iptv_player/services/tv_mode.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Rappel de match en haut à droite (à la place de l'heure) : compte à
/// rebours avec une barre qui avance ; un clic (souris, OK de la télécommande
/// ou bouton du téléphone) lance la chaîne.
class ReminderBanner extends StatefulWidget {
  const ReminderBanner({super.key});

  @override
  State<ReminderBanner> createState() => _ReminderBannerState();
}

class _ReminderBannerState extends State<ReminderBanner> {
  Timer? _tick;
  final _focus = FocusNode(debugLabel: 'reminder');

  @override
  void initState() {
    super.initState();
    MatchReminders.due.addListener(_changed);
  }

  @override
  void dispose() {
    MatchReminders.due.removeListener(_changed);
    _tick?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    _tick?.cancel();
    if (MatchReminders.due.value != null) {
      _tick = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
      // Sur la télé : OK lance directement le match.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && TvMode.isTv && MatchReminders.due.value != null) _focus.requestFocus();
      });
    }
    if (mounted) setState(() {});
  }

  Widget _badge(String url) => SizedBox(
        width: 34,
        height: 34,
        child: url.isEmpty
            ? const Icon(Icons.shield_outlined, color: Colors.white54)
            : CachedNetworkImage(
                imageUrl: '$url/tiny',
                fit: BoxFit.contain,
                errorWidget: (_, __, ___) => const Icon(Icons.shield_outlined, color: Colors.white54),
              ),
      );

  @override
  Widget build(BuildContext context) {
    final r = MatchReminders.due.value;
    if (r == null) return const SizedBox.shrink();
    final now = DateTime.now();
    final left = r.start.difference(now);
    final started = left.isNegative;
    final total = MatchReminders.before.inSeconds;
    final progress = started ? 1.0 : (1 - left.inSeconds / total).clamp(0.0, 1.0);
    final mm = left.inMinutes.abs();
    final ss = (left.inSeconds.abs() % 60).toString().padLeft(2, '0');
    final when = started ? 'Commencé depuis $mm min' : 'Commence dans $mm:$ss';
    final channel = r.channels.isEmpty ? 'Chaîne à choisir dans Sport' : r.channels.first.$2;
    return Positioned(
      top: 14,
      right: 18,
      width: 380,
      child: Material(
        color: Colors.transparent,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: InkWell(
              focusNode: _focus,
              onTap: () => MatchReminders.watch(r),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.62),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFFB9F35A).withValues(alpha: 0.6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.notifications_active, color: Color(0xFFB9F35A), size: 18),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '$when · ${MatchReminders.hm(r.start)}',
                            style: const TextStyle(color: Color(0xFFB9F35A), fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                        InkWell(
                          onTap: MatchReminders.dismiss,
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.close, color: Colors.white54, size: 18),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _badge(r.homeBadge),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            r.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (r.away.isNotEmpty) _badge(r.awayBadge),
                        const SizedBox(width: 6),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 4,
                        backgroundColor: Colors.white12,
                        valueColor: const AlwaysStoppedAnimation(Color(0xFFB9F35A)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.play_circle_fill, color: Colors.white, size: 18),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Regarder sur $channel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
