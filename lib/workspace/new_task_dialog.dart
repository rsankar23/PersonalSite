import 'package:flutter/material.dart';

import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import 'ws_widgets.dart';

Future<void> showNewTaskDialog(BuildContext context, {String? initialTitle}) {
  final state = WorkspaceScope.read(context);
  return showWsDialog<void>(
    context,
    (ctx) => _NewTaskForm(state: state, initialTitle: initialTitle),
  );
}

class _NewTaskForm extends StatefulWidget {
  const _NewTaskForm({required this.state, this.initialTitle});
  final WorkspaceState state;
  final String? initialTitle;

  @override
  State<_NewTaskForm> createState() => _NewTaskFormState();
}

class _NewTaskFormState extends State<_NewTaskForm> {
  late final TextEditingController _title;
  final _description = TextEditingController();
  Assignee? _assignee = Assignee.owner;
  Priority _priority = Priority.medium;
  late DateTime _due;
  late String _linked;
  bool _submitted = false;

  static const _personal = 'Personal · Planning';

  late final List<DateTime> _dueOptions = [
    for (var d = 19; d <= 25; d++) DateTime(2026, 10, d, 14),
  ];

  late final List<String> _linkOptions = [
    _personal,
    for (final d in widget.state.drafts) 'Medium · ${d.title}',
    'YouTube · From prompt to pipeline',
  ];

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.initialTitle ?? '');
    _due = _dueOptions.first;
    _linked = _personal;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  bool get _titleError => _submitted && _title.text.trim().isEmpty;

  void _create() {
    setState(() => _submitted = true);
    if (_title.text.trim().isEmpty || _assignee == null) return;
    widget.state.addTask(
      title: _title.text.trim(),
      description: _description.text.trim(),
      assignee: _assignee!,
      due: _due,
      priority: _priority,
      linked: _linked,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final open = widget.state.openTasks.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const DialogHeader(
          'NEW TASK / DEMO',
          'Make the next step explicit.',
          subtitle:
              'Add a task for yourself or an agent. Demo assignments do not start an agent run.',
        ),
        const SizedBox(height: 20),
        const FieldLabel('Task name *'),
        TextField(
          controller: _title,
          autofocus: true,
          style: AppText.sans(13, height: 1.3),
          decoration: wsInput(error: _titleError),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _create(),
        ),
        const SizedBox(height: 6),
        Text(
          _titleError
              ? 'Enter a task name to continue.'
              : 'A task name and assignee are required.',
          style: AppText.sans(10,
              color: _titleError ? AppColors.errorText : AppColors.muted),
        ),
        const SizedBox(height: 16),
        const FieldLabel('Description'),
        TextField(
          controller: _description,
          minLines: 2,
          maxLines: 4,
          style: AppText.sans(13, height: 1.5),
          decoration: wsInput(),
        ),
        const SizedBox(height: 16),
        const FieldLabel('Assigned to *'),
        WsSelect<Assignee>(
          semanticLabel: 'Assigned to',
          value: _assignee!,
          items: Assignee.values,
          labelOf: (a) => a.long,
          onChanged: (a) => setState(() => _assignee = a),
        ),
        const SizedBox(height: 6),
        Text(
          'Also available: Medium agent or YouTube agent. Source-review approval stays with the owner.',
          style: AppText.sans(10, color: AppColors.muted, height: 1.4),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Due date · Sample'),
                  WsSelect<DateTime>(
                    semanticLabel: 'Due date',
                    value: _due,
                    items: _dueOptions,
                    labelOf: (d) =>
                        '${d.day} Oct 2026 · ${d.hour.toString().padLeft(2, '0')}:00',
                    onChanged: (d) => setState(() => _due = d),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Priority'),
                  WsSelect<Priority>(
                    semanticLabel: 'Priority',
                    value: _priority,
                    items: Priority.values,
                    labelOf: (p) => p.label,
                    onChanged: (p) => setState(() => _priority = p),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const FieldLabel('Linked work'),
        WsSelect<String>(
          semanticLabel: 'Linked work',
          value: _linked,
          items: _linkOptions,
          labelOf: (s) => s,
          onChanged: (s) => setState(() => _linked = s),
        ),
        const SizedBox(height: 18),
        InfoBar(
          'Ready to create · This example adds the task to the sample list: $open open tasks become ${open + 1}. Status starts as To do.',
          bg: AppColors.accentTint,
          fg: AppColors.accent,
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerRight,
          child: Wrap(
            spacing: 10,
            children: [
              WsButton('Cancel', onPressed: () => Navigator.of(context).pop()),
              WsButton('Create task', primary: true, onPressed: _create),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'STATIC DEMO · Nothing leaves this device. All dates use the sample day.',
          style: AppText.mono(9, height: 1.5),
        ),
      ],
    );
  }
}
