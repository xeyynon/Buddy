import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/format.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../../models/clock_time.dart';
import '../../models/time_range.dart';
import '../../models/timetable.dart';
import '../import/manual_entry.dart';
import '../import/slot_template.dart';
import '../import/timetable_draft.dart';
import 'review_controller.dart';
import 'semester_name.dart';

/// Every import ends here (R-3): the student checks, corrects and saves.
///
/// Review lists periods (one per VTOP grid cell); Today and Timetable show
/// back-to-back periods of a lab as one class (U-05).
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.draft});

  final TimetableDraft draft;

  static Future<void> open(BuildContext context, TimetableDraft draft) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReviewScreen(draft: draft)));

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final ReviewController _review = ReviewController(widget.draft);
  bool _saving = false;
  String? _saveError;

  @override
  void dispose() {
    _review.dispose();
    super.dispose();
  }

  /// Weekly classes of the saved timetable this import would replace with none.
  int _classesLost(AppState state) => _review.sessions.isEmpty ? (state.schedule?.sessions.length ?? 0) : 0;

  Future<void> _save() async {
    final state = AppScope.of(context);
    final lost = _classesLost(state);
    if (lost > 0 && !await _confirmReplaceWithNone(state.timetable!.semester, lost)) return;
    if (!mounted) return;
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await state.saveTimetable(_review.buildTimetable(state.clock()));
    } on Object {
      // Plain cause and next step; never the exception's own text (U-06).
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = 'Couldn\'t save the timetable: the phone\'s storage did not accept it. '
              'Try again. If it keeps failing, free some storage space first.';
        });
      }
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    state.selectTab(AppTab.today);
    Navigator.of(context).popUntil((r) => r.isFirst);
    messenger.showSnackBar(const SnackBar(content: Text('Timetable saved')));
  }

  Future<bool> _confirmReplaceWithNone(String semester, int classes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace your timetable with no classes?'),
          content: Text('$semester has ${classCount(classes)} a week. This import has none, so saving '
              'removes them and their reminders.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep current')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace')),
          ],
        ),
      ) ??
      false;

  Future<void> _edit(DraftSession s) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _EditClassSheet(
        session: s,
        onConfirm: (time, venue, title) => _review.confirm(s, time: time, venue: venue, title: title),
        onDelete: () => _delete(s),
      ),
    );
  }

  void _delete(DraftSession s) {
    final at = _review.delete(s);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Deleted ${s.courseCode} on ${weekdayName(s.weekday)}'),
        action: SnackBarAction(label: 'Undo', onPressed: () => _review.restore(at, s)),
      ));
  }

  Future<void> _add() async {
    final added = await showModalBottomSheet<List<DraftSession>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AddClassSheet(
        layouts: AppScope.of(context).layouts,
        importLayout: widget.draft.layout,
        semesterId: widget.draft.semesterId,
      ),
    );
    if (added != null && added.isNotEmpty) _review.add(added);
  }

  Future<bool> _confirmLeave() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Leave without saving?'),
          content: const Text('Nothing from this import has been saved.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep checking')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final state = AppScope.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmLeave()) navigator.pop();
      },
      child: ListenableBuilder(
        listenable: _review,
        builder: (context, _) {
          final blocker = _review.saveBlocker;
          final toCheck = _review.toReviewCount;
          final lost = _classesLost(state);
          // One short line beside the button: why it is off, or what is left (U-08, U-09).
          final barLine = blocker ??
              (lost > 0
                  ? 'Saving replaces ${classCount(lost)} with none'
                  : toCheck > 0
                      ? '${periodCount(toCheck)} still to check'
                      : null);
          return Scaffold(
            appBar: AppBar(title: const Text('Review')),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
              children: [
                _Summary(review: _review, replacing: state.timetable, classesLost: lost),
                ..._notes(),
                ..._days(c),
                if (widget.draft.withoutClasses.isNotEmpty) ..._withoutClasses(c),
                const SizedBox(height: Space.xl),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton.icon(
                    onPressed: _add,
                    icon: const Icon(Icons.add),
                    label: const Text('Add a class'),
                  ),
                ),
              ],
            ),
            bottomNavigationBar: SafeArea(
              child: Material(
                color: c.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.page, vertical: Space.md),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_saveError != null) ...[
                        Notice(_saveError!, tone: NoticeTone.failure),
                        const SizedBox(height: Space.sm),
                      ],
                      if (barLine != null) ...[
                        Text(
                          barLine,
                          style: TextStyles.body2.copyWith(color: blocker != null || lost > 0 ? c.ink : c.warnInk),
                        ),
                        const SizedBox(height: Space.sm),
                      ],
                      FilledButton(
                        onPressed: blocker != null || _saving ? null : _save,
                        child: Text(_saving ? 'Saving…' : 'Save timetable'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _notes() => [
        for (final n in widget.draft.notes) ...[
          const SizedBox(height: Space.md),
          Notice(n, tone: NoticeTone.check),
        ],
      ];

  List<Widget> _days(AppColors c) {
    final sessions = _review.sessions;
    final days = {for (final s in sessions) s.weekday}.toList()..sort();
    return [
      for (final day in days) ...[
        SectionHeading(weekdayName(day), trailing: periodCount(sessions.where((s) => s.weekday == day).length)),
        SurfaceCard(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          // Spacing separates the rows; no hairline under each (UI-19).
          child: Column(
            children: [
              for (final s in sessions.where((s) => s.weekday == day).toList()..sort(_byTime))
                _DraftRow(session: s, onTap: () => _edit(s)),
            ],
          ),
        ),
      ],
    ];
  }

  List<Widget> _withoutClasses(AppColors c) => [
        SectionHeading('Courses without classes', trailing: '${widget.draft.withoutClasses.length}'),
        Text('These have no weekly classes, so they get no reminders.',
            style: TextStyles.body2.copyWith(color: c.inkMuted)),
        const SizedBox(height: Space.sm),
        for (final e in widget.draft.withoutClasses)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child:
                Text('${e.courseCode} · ${e.title} · ${e.courseType}', style: TextStyles.body2.copyWith(color: c.ink)),
          ),
      ];

  static int _byTime(DraftSession a, DraftSession b) {
    if (a.time == null || b.time == null) return a.time == null ? (b.time == null ? 0 : 1) : -1;
    return a.time!.start.compareTo(b.time!.start);
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.review, required this.replacing, required this.classesLost});

  final ReviewController review;

  /// The saved timetable this import would replace, if any.
  final Timetable? replacing;
  final int classesLost;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final d = review.draft;
    final n = review.sessions.length;
    final toCheck = review.toReviewCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Nothing is saved until you tap Save timetable.', style: TextStyles.body2.copyWith(color: c.inkMuted)),
        const SizedBox(height: Space.md),
        if (review.asksSemester)
          _SemesterField(review: review)
        else
          // The semester as VTOP names it; its internal id is not shown (U-17).
          Text(d.semesterName!, style: TextStyles.title3.copyWith(color: c.ink)),
        const SizedBox(height: Space.md),
        Text(
          '${periodCount(review.readCount)} read from ${sourceLabel(d.source)}',
          style: TextStyles.body1.copyWith(color: c.ink),
        ),
        if (review.addedCount > 0)
          Text('${periodCount(review.addedCount)} added by you', style: TextStyles.body1.copyWith(color: c.ink)),
        if (n > 0)
          Text(
            'One period per VTOP grid cell. Back-to-back periods of a lab show as one class on '
            'Today and Timetable.',
            style: TextStyles.body2.copyWith(color: c.inkMuted),
          ),
        if (classesLost > 0) ...[
          const SizedBox(height: Space.sm),
          Notice(
            'This import has no classes. Saving it replaces ${replacing!.semester} and its '
            '${classCount(classesLost)} a week, and their reminders stop.',
            tone: NoticeTone.check,
          ),
        ],
        if (toCheck == 0)
          Text(n == 0 ? 'No weekly classes' : 'Nothing flagged. Look them over, then save.',
              style: TextStyles.body2.copyWith(color: c.inkMuted))
        else
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Notice(
              '${toCheck == 1 ? '1 period needs' : '$toCheck periods need'} checking. '
              'Tap a period to correct or confirm it.',
              tone: NoticeTone.check,
            ),
          ),
      ],
    );
  }
}

/// The semester name, when the import did not give one (U-03). With a VTOP
/// semester id the year is known, so the student picks the term; the name stays
/// editable (VTOP also writes names like "Short Summer Semester I 2024-25").
class _SemesterField extends StatefulWidget {
  const _SemesterField({required this.review});
  final ReviewController review;

  @override
  State<_SemesterField> createState() => _SemesterFieldState();
}

class _SemesterFieldState extends State<_SemesterField> {
  late final _text = TextEditingController(text: widget.review.semester);

  /// From the class numbers when the import has them; for screenshots (which
  /// never show them) a guess from today's date that the student confirms by
  /// picking a term (bugs.md O-07).
  late final String? _idYear = academicYearOf(widget.review.draft.semesterId);
  late final String? _year = _idYear ??
      (widget.review.draft.source == ImportSource.screenshots
          ? academicYearAt(AppScope.of(context).clock())
          : null);
  bool get _yearGuessed => _idYear == null && _year != null;

  /// Known semesters with the same grid first, then the terms of [_year]
  /// (O-07). None is picked for the student: semesters can share a grid.
  late final _choices = semesterChoices(matched: widget.review.draft.matchedSemesters, academicYear: _year);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// The field shows "Needed to save" in red only after the student has
  /// emptied it; before that the reason is plain helper text and the line
  /// beside Save says what is missing.
  bool _touched = false;

  void _set(String name) {
    widget.review.semester = name;
    setState(() => _touched = true);
  }

  String get _reason {
    final missing = switch (widget.review.draft.source) {
      ImportSource.screenshots => "Screenshots don't show the semester name.",
      ImportSource.copiedText => "The copied page doesn't include the semester name.",
      _ => "This import doesn't include the semester name.",
    };
    if (_choices.matched.isNotEmpty) {
      return '$missing Pick it from the list, or type it as VTOP shows it.';
    }
    if (_year == null) return '$missing Type it as VTOP shows it.';
    return _yearGuessed
        ? '$missing $_year is this academic year. Pick the term, then edit the name if your '
            'screenshots are from another year or VTOP shows it differently.'
        : '$missing The year $_year comes from your class numbers. Pick the term, then edit the name '
            'if VTOP shows it differently.';
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final year = _year;
    final choices = _choices;
    final named = _text.text.trim();
    final empty = named.isEmpty;
    Widget group(String label) => Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Semantics(
            header: true,
            child: Text(label, style: TextStyles.body2.copyWith(color: c.inkMuted, fontWeight: FontWeight.w600)),
          ),
        );
    Widget choice(String name) => RadioListTile<String>(
          value: name,
          contentPadding: EdgeInsets.zero,
          title: Text(name, style: TextStyles.body1.copyWith(color: c.ink)),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (choices.matched.isNotEmpty || choices.terms.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text('Which semester is this?', style: TextStyles.title3.copyWith(color: c.ink)),
          ),
          RadioGroup<String>(
            // Selected only while the field holds exactly one of the names, so
            // a name edited by hand selects nothing.
            groupValue: [...choices.matched, ...choices.terms].contains(named) ? named : null,
            onChanged: (name) {
              if (name == null) return;
              _text.text = name;
              _set(name);
            },
            // A small gap between each radio and its name keeps the names on
            // one line longer at large text on a narrow phone.
            child: ListTileTheme(
              data: const ListTileThemeData(horizontalTitleGap: Space.xs, minLeadingWidth: 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (choices.matched.isNotEmpty) ...[
                    group('Your grid matches these semesters'),
                    Text('More than one semester can have the same grid, so yours may not be listed here.',
                        style: TextStyles.body2.copyWith(color: c.inkMuted)),
                    for (final name in choices.matched) choice(name),
                    if (choices.terms.isNotEmpty)
                      group(_yearGuessed ? 'This academic year' : 'From your class numbers'),
                  ],
                  for (final name in choices.terms) choice(name),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.sm),
        ],
        TextField(
          controller: _text,
          onChanged: _set,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'Semester name',
            hintText: 'For example, Winter Semester ${year ?? '2025-26'}',
            // Once a name is there, the "missing" reason no longer applies (O-08).
            helperText: empty ? _reason : null,
            helperMaxLines: 4,
            // The blocker, beside its cause (U-09).
            errorText: empty && _touched ? 'Needed to save. $_reason' : null,
          ),
        ),
      ],
    );
  }
}

/// One imported period. A period to check shows a flag and its notes in words
/// (no tinted fill). TalkBack hears the facts in words and "edit" as the action.
class _DraftRow extends StatelessWidget {
  const _DraftRow({required this.session, required this.onTap});

  final DraftSession session;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = session;
    final timeDoubt = s.certainty[DraftField.time] != Certainty.confirmed || s.time == null;
    final checkText = s.notes.isEmpty ? 'Check this period.' : s.notes.join(' ');
    final spoken = [
      s.time == null ? 'No time' : spokenRange(s.time!.start, s.time!.end),
      s.title == null ? s.courseCode : '${s.courseCode}, ${s.title}',
      'room ${s.venue}',
      kindLabel(s.kind),
      if (s.component.isNotEmpty) s.component,
      spokenSlots([s.slot]),
      if (s.needsReview) 'Check: $checkText',
    ].join('. ');
    return Semantics(
      container: true,
      button: true,
      label: spoken,
      onTapHint: 'edit this period',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Sizes.touch),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.time == null ? 'No time' : formatRange(s.time!.start, s.time!.end),
                        style: TextStyles.figure
                            .copyWith(color: s.time == null ? c.errorInk : (timeDoubt ? c.warnInk : c.ink)),
                      ),
                      Text(s.title == null ? s.courseCode : '${s.courseCode} · ${s.title}',
                          style: TextStyles.title3.copyWith(color: c.ink)),
                      Text(
                        [s.venue, kindLabel(s.kind), if (s.component.isNotEmpty) s.component, s.slot].join(' · '),
                        style: TextStyles.body2.copyWith(color: c.ink),
                      ),
                      if (s.time == null)
                        Text('Needed to save: give it a time or delete it.',
                            style: TextStyles.body2.copyWith(color: c.errorInk)),
                      if (s.needsReview) ...[
                        const SizedBox(height: Space.xs),
                        Notice(checkText, tone: NoticeTone.check, title: 'Check'),
                      ],
                    ],
                  ),
                ),
                Icon(Icons.edit_outlined, size: 20, color: c.inkMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A time shown like a field; tapping opens the 24-hour time picker (U-17).
class _TimeField extends StatelessWidget {
  const _TimeField({required this.label, required this.value, required this.error, required this.onTap});

  final String label;
  final ClockTime? value;
  final String? error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      label: '$label, ${value?.toString() ?? 'not set'}${error == null ? '' : '. $error'}',
      onTapHint: 'choose a time',
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.control),
        child: InputDecorator(
          isEmpty: value == null,
          decoration: InputDecoration(
            labelText: label,
            errorText: error,
            suffixIcon: const Icon(Icons.schedule),
          ),
          child: Text(value?.toString() ?? '', style: TextStyles.figure.copyWith(color: c.ink)),
        ),
      ),
    );
  }
}

/// The phone's time picker, always 24-hour like VTOP.
Future<ClockTime?> pickClockTime(BuildContext context, {required ClockTime? initial, required String title}) async {
  final picked = await showTimePicker(
    context: context,
    initialTime: TimeOfDay(hour: initial?.hour ?? 8, minute: initial?.minute ?? 0),
    helpText: title,
    builder: (context, child) =>
        MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
  );
  return picked == null ? null : ClockTime(picked.hour, picked.minute);
}

class _EditClassSheet extends StatefulWidget {
  const _EditClassSheet({required this.session, required this.onConfirm, required this.onDelete});

  final DraftSession session;
  final void Function(TimeRange time, String venue, String? title) onConfirm;
  final VoidCallback onDelete;

  @override
  State<_EditClassSheet> createState() => _EditClassSheetState();
}

class _EditClassSheetState extends State<_EditClassSheet> {
  late ClockTime? _start = widget.session.time?.start;
  late ClockTime? _end = widget.session.time?.end;
  late final _venue = TextEditingController(text: widget.session.venue);
  late final _title = TextEditingController(text: widget.session.title ?? '');
  String? _startError, _endError, _venueError;

  @override
  void dispose() {
    for (final t in [_venue, _title]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> _pick({required bool start}) async {
    final picked = await pickClockTime(context,
        initial: start ? (_start ?? _end) : (_end ?? _start), title: start ? 'Starts' : 'Ends');
    if (picked == null || !mounted) return;
    setState(() => start ? _start = picked : _end = picked);
  }

  void _confirm() {
    final start = _start;
    final end = _end;
    setState(() {
      _startError = start == null ? 'Choose the start time' : null;
      _endError = end == null
          ? 'Choose the end time'
          : (start != null && !start.isBefore(end) ? 'Must be after the start time' : null);
      _venueError = _venue.text.trim().isEmpty ? 'Type the room' : null;
    });
    if (_startError != null || _endError != null || _venueError != null) return;
    widget.onConfirm(TimeRange(start!, end!), _venue.text, _title.text);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = widget.session;
    final timeWidth = MediaQuery.textScalerOf(context).scale(150).clamp(150.0, 400.0);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${s.courseCode} · ${weekdayName(s.weekday)}', style: TextStyles.title2.copyWith(color: c.ink)),
            Text('${kindLabel(s.kind)} · ${s.slot}', style: TextStyles.body2.copyWith(color: c.inkMuted)),
            if (s.needsReview) ...[
              const SizedBox(height: Space.md),
              Notice(s.notes.isEmpty ? 'Check this period.' : s.notes.join(' '), tone: NoticeTone.check),
            ],
            const SizedBox(height: Space.lg),
            Wrap(
              spacing: Space.md,
              runSpacing: Space.md,
              children: [
                SizedBox(
                  width: timeWidth,
                  child:
                      _TimeField(label: 'Starts', value: _start, error: _startError, onTap: () => _pick(start: true)),
                ),
                SizedBox(
                  width: timeWidth,
                  child: _TimeField(label: 'Ends', value: _end, error: _endError, onTap: () => _pick(start: false)),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _venue,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(labelText: 'Room', errorText: _venueError),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _title,
              decoration: const InputDecoration(labelText: 'Course title (optional)'),
            ),
            const SizedBox(height: Space.xl),
            FilledButton(onPressed: _confirm, child: const Text('Confirm class')),
            const SizedBox(height: Space.sm),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                widget.onDelete();
              },
              style: TextButton.styleFrom(foregroundColor: c.errorInk),
              child: const Text('Delete class'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Where the times of an added class come from: this import's own grid, or a
/// shipped semester.
class _TimesSource {
  const _TimesSource(this.template, this.label, {required this.fromImport});

  final SlotTemplate template;
  final String label;
  final bool fromImport;
}

class _AddClassSheet extends StatefulWidget {
  const _AddClassSheet({required this.layouts, required this.importLayout, required this.semesterId});

  final List<SlotTemplate> layouts;

  /// This import's own grid ([TimetableDraft.layout]), when it has one.
  final SlotTemplate? importLayout;
  final String? semesterId;

  @override
  State<_AddClassSheet> createState() => _AddClassSheetState();
}

class _AddClassSheetState extends State<_AddClassSheet> {
  final _line = TextEditingController();
  late final List<_TimesSource> _sources = [
    if (widget.importLayout case final own?)
      _TimesSource(
        // Unnamed, so messages say "this semester's timetable"; a copy has the
        // import's own semester id, so its times count as confirmed.
        SlotTemplate(
          campus: own.campus,
          semester: null,
          semesterId: own.semesterId ?? widget.semesterId,
          columns: own.columns,
          days: own.days,
        ),
        'This import',
        fromImport: true,
      ),
    for (final t in widget.layouts) _TimesSource(t, t.semester ?? 'Unnamed semester', fromImport: false),
  ];
  late _TimesSource? _source = _sources.where((s) => s.fromImport).firstOrNull ??
      _sources.where((s) => s.template.semesterId != null && s.template.semesterId == widget.semesterId).firstOrNull;
  String? _error;

  @override
  void dispose() {
    _line.dispose();
    super.dispose();
  }

  bool get _otherSemester {
    final s = _source;
    if (s == null) return false;
    return s.template.semesterId == null || s.template.semesterId != widget.semesterId;
  }

  void _add() {
    final source = _source;
    if (source == null) {
      setState(() => _error = 'Choose where the class times come from.');
      return;
    }
    switch (parseManualEntry(_line.text)) {
      case ManualEntryError(:final message):
        setState(() => _error = message);
      case ManualEntryOk(:final entry):
        switch (sessionsFromManualEntry(entry, source.template, semesterId: widget.semesterId)) {
          case ManualSessionsError(:final message):
            setState(() => _error = message);
          case ManualSessionsOk(:final sessions):
            Navigator.pop(context, sessions);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add a class', style: TextStyles.title2.copyWith(color: c.ink)),
            const SizedBox(height: Space.sm),
            Text(
              'Type the slots, course code and room from VTOP\'s course list, then the title if you like.',
              style: TextStyles.body2.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: Space.lg),
            if (_sources.isEmpty)
              const Notice(
                  'This import has no grid and this version knows no semester\'s class times, '
                  'so slots can\'t be turned into times.',
                  tone: NoticeTone.failure)
            else ...[
              DropdownButtonFormField<_TimesSource>(
                initialValue: _source,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Class times from'),
                items: [
                  for (final s in _sources)
                    DropdownMenuItem(value: s, child: Text(s.label, overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (s) => setState(() => _source = s),
              ),
              if (_source case final s? when _otherSemester) ...[
                const SizedBox(height: Space.sm),
                Notice(
                    s.fromImport
                        ? 'Added classes will be marked Check: these times are not confirmed for your '
                            'semester.'
                        : 'Times from another semester can differ from yours. They will be marked Check.',
                    tone: NoticeTone.check),
              ],
              const SizedBox(height: Space.md),
              TextField(
                controller: _line,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: 'Class',
                  hintText: 'Slots, course code, room',
                  errorText: _error,
                ),
                onSubmitted: (_) => _add(),
              ),
              const SizedBox(height: Space.xl),
              FilledButton(onPressed: _add, child: const Text('Add class')),
            ],
          ],
        ),
      ),
    );
  }
}
