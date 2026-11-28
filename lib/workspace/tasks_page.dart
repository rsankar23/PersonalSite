import 'package:flutter/material.dart';

import '../state/workspace_state.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import 'new_task_dialog.dart';
import 'workspace_shell.dart';
import 'ws_widgets.dart';

class TasksPage extends StatefulWidget {
  const TasksPage({super.key});

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  bool _showCompleted = false;
  Assignee? _filter;
  bool _ascending = true;

  List<Task> _visible(WorkspaceState s) {
    final base = _showCompleted ? s.completedTasks : s.openTasks;
    final list = base.where((t) => _filter == null || t.assignee == _filter).toList()
      ..sort((a, b) =>
          _ascending ? a.due.compareTo(b.due) : b.due.compareTo(a.due));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.of(context).wide;
    final s = WorkspaceScope.of(context);
    final tasks = _visible(s);
    final selected = s.selectedTask;

    final toolbar = Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          _Tab(
            label: 'Open · ${s.openTasks.length}',
            active: !_showCompleted,
            onTap: () => setState(() => _showCompleted = false),
          ),
          const SizedBox(width: 8),
          _Tab(
            label: 'Completed · ${s.completedTasks.length}',
            active: _showCompleted,
            onTap: () => setState(() => _showCompleted = true),
          ),
        ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          PopupMenuButton<Assignee?>(
            tooltip: 'Filter by assignee',
            color: AppColors.surface,
            onSelected: (v) => setState(() => _filter = v),
            itemBuilder: (_) => [
              PopupMenuItem(
                  value: null,
                  child: Text('All assignees', style: AppText.sans(12))),
              for (final a in Assignee.values)
                PopupMenuItem(value: a, child: Text(a.short, style: AppText.sans(12))),
            ],
            child: IgnorePointer(
              child: WsButton(_filter?.short ?? 'All assignees',
                  icon: Icons.people_outline, onPressed: () {}),
            ),
          ),
          const SizedBox(width: 10),
          WsButton('Due date',
              icon: _ascending ? Icons.arrow_upward : Icons.arrow_downward,
              onPressed: () => setState(() => _ascending = !_ascending)),
        ]),
      ],
    );

    final list = _TaskList(
      tasks: tasks,
      wide: wide,
      state: s,
      showCompleted: _showCompleted,
      onOpen: (t) {
        s.selectTask(t.id);
        if (!wide) {
          showWsDialog<void>(
            context,
            (ctx) => _TaskDetail(
                key: ValueKey(t.id), task: t, state: s, inDialog: true),
          );
        }
      },
      onToggleCompleted: () => setState(() => _showCompleted = !_showCompleted),
    );

    return WorkspaceShell(
      route: Routes.tasks,
      crumb: 'Tasks',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageHeading(
            wide: wide,
            eyebrow: 'PRIVATE WORKSPACE',
            title: 'Make the next step explicit.',
            subtitle: 'One list for your own work and the work you assign to agents.',
            action: WsButton('New task',
                icon: Icons.add,
                primary: true,
                onPressed: () => showNewTaskDialog(context)),
          ),
          const SizedBox(height: 28),
          const DemoBanner(),
          const SizedBox(height: 24),
          toolbar,
          const SizedBox(height: 20),
          if (wide)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 743, child: list),
                const SizedBox(width: 18),
                Expanded(
                  flex: 367,
                  child: selected == null
                      ? const _EmptyDetail()
                      : _TaskDetail(
                          key: ValueKey(selected.id),
                          task: selected,
                          state: s,
                        ),
                ),
              ],
            )
          else
            list,
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? AppColors.ink : Colors.transparent,
        borderRadius: BorderRadius.circular(4),
        child: InkWell(
          borderRadius: BorderRadius.circular(4),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Text(label,
                style: AppText.sans(12,
                    color: active ? AppColors.background : AppColors.muted, height: 1.1)),
          ),
        ),
      ),
    );
  }
}

class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();

  @override
  Widget build(BuildContext context) => WsCard(
        padding: const EdgeInsets.all(28),
        child: Text('Select a task to see its details.',
            style: AppText.sans(12, color: AppColors.muted)),
      );
}

// --------------------------------------------------------------------- list

class _TaskList extends StatelessWidget {
  const _TaskList({
    required this.tasks,
    required this.wide,
    required this.state,
    required this.showCompleted,
    required this.onOpen,
    required this.onToggleCompleted,
  });

  final List<Task> tasks;
  final bool wide;
  final WorkspaceState state;
  final bool showCompleted;
  final ValueChanged<Task> onOpen;
  final VoidCallback onToggleCompleted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            border: Border.all(color: AppColors.border),
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              if (wide)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                  decoration: const BoxDecoration(
                      border:
                          Border(bottom: BorderSide(color: AppColors.border))),
                  child: Row(
                    children: const [
                      Expanded(
                          flex: 5,
                          child: MonoLabel('TASK / LINKED WORK', size: 9)),
                      Expanded(flex: 2, child: MonoLabel('ASSIGNED TO', size: 9)),
                      SizedBox(
                          width: 90, child: MonoLabel('DUE · DEMO', size: 9)),
                    ],
                  ),
                ),
              if (tasks.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                        showCompleted
                            ? 'No completed tasks match this filter.'
                            : 'No open tasks match this filter.',
                        style: AppText.sans(12, color: AppColors.muted)),
                  ),
                ),
              for (final t in tasks)
                _TaskRow(
                  task: t,
                  wide: wide,
                  selected: state.selectedTaskId == t.id,
                  onTap: () => onOpen(t),
                  onToggle: () => state.toggleTaskDone(t),
                ),
              InkWell(
                onTap: () => showNewTaskDialog(context),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
                  decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: AppColors.border))),
                  child: Text('+  Add a task and assign an owner',
                      style: AppText.sans(12, color: AppColors.accent)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.surfaceMuted,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                '${state.openFor(Assignee.owner)} for you · ${state.openFor(Assignee.medium)} for Medium agent · ${state.openFor(Assignee.youtube)} for YouTube agent',
                style: AppText.sans(11, color: AppColors.muted),
              ),
              const MonoLabel('ALL DATES ARE SAMPLE', size: 9),
            ],
          ),
        ),
        const SizedBox(height: 14),
        InkWell(
          onTap: onToggleCompleted,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              showCompleted
                  ? '›  Show open tasks'
                  : '›  Show ${state.completedTasks.length} completed sample tasks',
              style: AppText.sans(11, color: AppColors.muted),
            ),
          ),
        ),
      ],
    );
  }
}

Color _statusColor(TaskStatus s) => switch (s) {
      TaskStatus.inProgress => AppColors.accent,
      TaskStatus.changesNeeded => AppColors.amberText,
      TaskStatus.done => AppColors.greenText,
      TaskStatus.todo => AppColors.muted,
    };

class _TaskRow extends StatelessWidget {
  const _TaskRow({
    required this.task,
    required this.wide,
    required this.selected,
    required this.onTap,
    required this.onToggle,
  });

  final Task task;
  final bool wide;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final due = WorkspaceState.dueLabel(task.due);
    final isToday = WorkspaceState.isSampleDay(task.due);

    final title = Row(
      children: [
        Semantics(
          label: 'Mark ${task.title} complete',
          child: WsCheckbox(
            value: task.isDone,
            label: '',
            onChanged: (_) => onToggle(),
          ),
        ),
        const SizedBox(width: 2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(task.title,
                  style: AppText.sans(12,
                      height: 1.3,
                      weight: selected ? FontWeight.w600 : FontWeight.w400)),
              const SizedBox(height: 4),
              Text(task.linked,
                  style: AppText.sans(10, color: AppColors.muted, height: 1.3)),
            ],
          ),
        ),
      ],
    );

    final assignee = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(task.assignee.short, style: AppText.sans(11, height: 1.3)),
        const SizedBox(height: 3),
        Text(task.status.label,
            style: AppText.sans(10, color: _statusColor(task.status), height: 1.3)),
      ],
    );

    final dueText = Text(due,
        style: AppText.mono(10,
            color: isToday ? AppColors.accent : AppColors.muted, height: 1.3));

    return Material(
      color: selected ? AppColors.accentTint : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.border))),
          child: wide
              ? Row(
                  children: [
                    Expanded(flex: 5, child: title),
                    Expanded(flex: 2, child: assignee),
                    SizedBox(width: 90, child: dueText),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 27),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                              '${task.assignee.short} · ${task.status.label}',
                              style: AppText.sans(10,
                                  color: _statusColor(task.status))),
                          dueText,
                        ],
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------- detail

class _TaskDetail extends StatefulWidget {
  const _TaskDetail({
    super.key,
    required this.task,
    required this.state,
    this.inDialog = false,
  });

  final Task task;
  final WorkspaceState state;
  final bool inDialog;

  @override
  State<_TaskDetail> createState() => _TaskDetailState();
}

class _TaskDetailState extends State<_TaskDetail> {
  late Assignee _assignee = widget.task.assignee;
  late TaskStatus _status = widget.task.status;
  late Priority _priority = widget.task.priority;
  late DateTime _due = widget.task.due;

  List<DateTime> get _dueOptions {
    final opts = <DateTime>{
      widget.task.due,
      for (var d = 19; d <= 25; d++) DateTime(2026, 10, d, 14),
    }.toList()
      ..sort();
    return opts;
  }

  void _save() {
    final t = widget.task;
    t.assignee = _assignee;
    t.status = _status;
    t.priority = _priority;
    t.due = _due;
    widget.state.touch();
    ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved to the sample list. Nothing was sent anywhere.')));
    if (widget.inDialog) Navigator.of(context).pop();
  }

  void _complete() {
    widget.state.toggleTaskDone(widget.task);
    if (widget.inDialog) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild when shared state (e.g. source checks) changes.
    final s = WorkspaceScope.of(context);
    final t = widget.task;
    final draft = s.draftById(t.draftId);
    final isVideo = t.linked.startsWith('YouTube · From prompt');

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            MonoLabel('TASK DETAILS / DEMO', color: AppColors.accent),
            IconButton(
              tooltip: 'Close details',
              visualDensity: VisualDensity.compact,
              onPressed: () {
                if (widget.inDialog) {
                  Navigator.of(context).pop();
                } else {
                  s.selectTask(null);
                }
              },
              icon: const Icon(Icons.close, size: 18, color: AppColors.ink),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Semantics(
          header: true,
          child: Text(t.title, style: AppText.serif(26, height: 1.1)),
        ),
        if (t.description.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(t.description,
              style: AppText.sans(12, color: AppColors.muted, height: 1.6)),
        ],
        const SizedBox(height: 20),
        const FieldLabel('Assigned to'),
        WsSelect<Assignee>(
          semanticLabel: 'Assigned to',
          value: _assignee,
          items: Assignee.values,
          labelOf: (a) => a.long,
          onChanged: (a) => setState(() => _assignee = a),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Status'),
                  WsSelect<TaskStatus>(
                    semanticLabel: 'Status',
                    value: _status,
                    items: TaskStatus.values,
                    labelOf: (v) => v.label,
                    onChanged: (v) => setState(() => _status = v),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FieldLabel('Priority'),
                  WsSelect<Priority>(
                    semanticLabel: 'Priority',
                    value: _priority,
                    items: Priority.values,
                    labelOf: (v) => v.label,
                    onChanged: (v) => setState(() => _priority = v),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        const FieldLabel('Due date · Sample'),
        WsSelect<DateTime>(
          semanticLabel: 'Due date',
          value: _due,
          items: _dueOptions,
          labelOf: WorkspaceState.longDate,
          onChanged: (d) => setState(() => _due = d),
        ),
        if (draft != null && draft.sources.isNotEmpty) ...[
          const SizedBox(height: 20),
          const Divider(color: AppColors.border, height: 1),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Source check',
                  style: AppText.sans(13, height: 1.2, weight: FontWeight.w600)),
              Text('${draft.checkedCount} / ${draft.sources.length} complete',
                  style: AppText.sans(11, color: AppColors.muted)),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < draft.sources.length; i++)
            WsCheckbox(
              value: draft.checks[i],
              label: draft.sources[i],
              onChanged: (_) => s.toggleSourceCheck(draft, i),
            ),
          const SizedBox(height: 14),
          _LinkedBlock(
            label: 'LINKED MEDIUM DRAFT',
            title: draft.title,
            onTap: () {
              s.selectDraft(draft.id);
              if (widget.inDialog) Navigator.of(context).pop();
              goTo(context, Routes.medium);
            },
          ),
        ],
        if (isVideo) ...[
          const SizedBox(height: 20),
          _LinkedBlock(
            label: 'LINKED YOUTUBE VIDEO',
            title: 'From prompt to pipeline',
            onTap: () {
              if (widget.inDialog) Navigator.of(context).pop();
              goTo(context, Routes.youtube);
            },
          ),
          const SizedBox(height: 14),
          WsButton('Open video review', onPressed: () {
            if (widget.inDialog) Navigator.of(context).pop();
            goTo(context, Routes.youtube);
          }),
        ],
        const SizedBox(height: 20),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            WsButton('Save changes', primary: true, onPressed: _save),
            WsButton(t.isDone ? 'Reopen' : 'Mark complete',
                icon: t.isDone ? Icons.undo : Icons.check, onPressed: _complete),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          'Assign to an agent to queue work. In demo mode, assignments are illustrative and no task is executed.',
          style: AppText.sans(10, color: AppColors.muted, height: 1.5),
        ),
      ],
    );

    if (widget.inDialog) return content;
    return WsCard(padding: const EdgeInsets.all(26), child: content);
  }
}

class _LinkedBlock extends StatelessWidget {
  const _LinkedBlock(
      {required this.label, required this.title, required this.onTap});
  final String label, title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.accentTint,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          MonoLabel(label, color: AppColors.accent, size: 9),
          const SizedBox(height: 8),
          TextLink('$title ↗',
              style: AppText.sans(12, color: AppColors.accent, height: 1.3),
              onTap: onTap),
        ],
      ),
    );
  }
}
