import 'dart:async';

import 'package:flutter/material.dart';

import '../models/class_session.dart';
import 'format.dart';
import 'tokens.dart';

/// How a [Notice] reads: plain facts, something to check, or a failure.
enum NoticeTone { info, check, failure }

/// A quiet message, no fill or box (UI-13, UI-24). Shapes differ by state
/// (UI-153/154): info has no mark at all (UI-17: no circled "i"); "check" is a
/// flag in amber ink; "failed" is a warning triangle in red ink. The word
/// always carries the meaning; the icon is hidden from screen readers.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.tone = NoticeTone.info, this.title});

  /// The words; may be empty when [title] says it all.
  final String text;
  final String? title;
  final NoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (IconData? icon, Color ink) = switch (tone) {
      NoticeTone.info => (null, c.ink),
      NoticeTone.check => (Icons.flag_outlined, c.warnInk),
      NoticeTone.failure => (Icons.warning_amber_rounded, c.errorInk),
    };
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null) Text(title!, style: TextStyles.title3.copyWith(color: ink)),
        if (text.isNotEmpty) Text(text, style: TextStyles.body2.copyWith(color: ink)),
      ],
    );
    return Semantics(
      liveRegion: tone == NoticeTone.failure,
      child: icon == null
          ? words
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  // The mark grows with the text so it stays beside its words at 2x.
                  child: ExcludeSemantics(
                      child: Icon(icon, size: MediaQuery.textScalerOf(context).scale(20), color: ink)),
                ),
                const SizedBox(width: Space.sm),
                Expanded(child: words),
              ],
            ),
    );
  }
}

/// A spinner that appears only after [Motion.loaderDelay] and fades in, so
/// quick loads never flash (UI-64). Under reduced motion it appears without
/// the fade (UI-70).
class DelayedLoader extends StatefulWidget {
  const DelayedLoader({super.key, required this.label});

  /// What is loading, for screen readers and as the visible caption.
  final String label;

  @override
  State<DelayedLoader> createState() => _DelayedLoaderState();
}

class _DelayedLoaderState extends State<DelayedLoader> {
  bool _show = false;
  late final Timer _delay;

  @override
  void initState() {
    super.initState();
    _delay = Timer(Motion.loaderDelay, () => setState(() => _show = true));
  }

  @override
  void dispose() {
    _delay.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    return Center(
      child: AnimatedOpacity(
        opacity: _show ? 1 : 0,
        duration: still ? Duration.zero : Motion.standard,
        curve: Motion.easeOut,
        child: Semantics(
          liveRegion: true,
          label: widget.label,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: Space.md),
              ExcludeSemantics(
                child: Text(widget.label, style: TextStyles.body2.copyWith(color: c.inkMuted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Centred empty or problem state: title, one sentence, at most one action (UI-59).
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    required this.message,
    this.action,
    this.tone = NoticeTone.info,
  });

  final String title;
  final String message;
  final Widget? action;
  final NoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight - 2 * Space.xl),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title,
                        textAlign: TextAlign.center,
                        style: TextStyles.title2.copyWith(
                            color: tone == NoticeTone.failure ? c.errorInk : c.ink)),
                  ),
                  const SizedBox(height: Space.sm),
                  Text(message,
                      textAlign: TextAlign.center, style: TextStyles.body1.copyWith(color: c.inkMuted)),
                  if (action != null) ...[const SizedBox(height: Space.xl), action!],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A heading inside a screen ("Now", "Next", a weekday).
class SectionHeading extends StatelessWidget {
  const SectionHeading(this.text, {super.key, this.trailing, this.status});

  final String text;

  /// A short fact beside the heading, e.g. "6 classes".
  final String? trailing;

  /// A word that marks this section, e.g. "Today" on Timetable (accent ink,
  /// like "Now"; the normal state gets none, UI-155).
  final String? status;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.xl, bottom: Space.sm),
      child: MergeSemantics(
        child: Semantics(
          header: true,
          child: Wrap(
            spacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(text, style: TextStyles.title2.copyWith(color: c.ink)),
              if (status != null)
                Text(status!, style: TextStyles.body2.copyWith(color: c.accent, fontWeight: FontWeight.w600)),
              if (trailing != null) Text(trailing!, style: TextStyles.body2.copyWith(color: c.inkMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A flat surface card separated from the page by tone only (UI-21).
class SurfaceCard extends StatelessWidget {
  const SurfaceCard({super.key, required this.child, this.padding = const EdgeInsets.all(Space.lg)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Material(
        // A Material (not a DecoratedBox) so ink splashes of rows show on it.
        color: AppColors.of(context).surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.card)),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      );
}

/// One class as a list row: time, course, room, theory/lab and slots.
/// Shows only what the timetable holds; a missing title is simply left out.
class SessionRow extends StatelessWidget {
  const SessionRow({super.key, required this.session, this.status, this.muted = false});

  final ClassSession session;

  /// A word beside the time: "Now" (accent) or "Done" (muted). The normal
  /// state gets none (UI-155).
  final String? status;

  /// Finished classes are muted (still readable) and say "Done" in words (U-14).
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final ink = muted ? c.inkMuted : c.ink;
    final s = session;
    final course = s.courseTitle == null ? s.courseCode : '${s.courseCode} · ${s.courseTitle}';
    // TalkBack reads the visible facts in words: "to" for the dash, "room",
    // "slots L43 and L44" for "L43+L44" (U-13).
    final spoken = [
      if (status != null) status!,
      spokenRange(s.start, s.end),
      s.courseTitle == null ? s.courseCode : '${s.courseCode}, ${s.courseTitle}',
      'room ${s.venue}',
      kindLabel(s.kind),
      spokenSlots(s.slots),
    ].join('. ');
    return Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      // Full width, left-aligned, whatever the parent column does.
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(formatRange(s.start, s.end), style: TextStyles.figure.copyWith(color: ink)),
                if (status != null)
                  Text(status!,
                      style: TextStyles.body2.copyWith(
                          color: muted ? c.inkMuted : c.accent, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(course, style: TextStyles.title3.copyWith(color: ink)),
            Text(
              '${s.venue} · ${kindLabel(s.kind)} · ${s.slots.join('+')}',
              style: TextStyles.body2.copyWith(color: muted ? c.inkMuted : c.ink),
            ),
          ],
        ),
      ),
    );
  }
}
