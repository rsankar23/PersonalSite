import 'dart:async';

import 'package:flutter/material.dart';

/// All data in the private workspace is sample data. Nothing here talks to a
/// backend; runs and sign-in are simulated.

// ------------------------------------------------------------------- models

enum Assignee { owner, medium, youtube }

extension AssigneeX on Assignee {
  String get short => switch (this) {
        Assignee.owner => 'Revath',
        Assignee.medium => 'Medium agent',
        Assignee.youtube => 'YouTube agent',
      };
  String get long => switch (this) {
        Assignee.owner => 'Revath Sankar (owner)',
        Assignee.medium => 'Medium agent',
        Assignee.youtube => 'YouTube agent',
      };
}

enum TaskStatus { todo, inProgress, changesNeeded, done }

extension TaskStatusX on TaskStatus {
  String get label => switch (this) {
        TaskStatus.todo => 'To do',
        TaskStatus.inProgress => 'In progress',
        TaskStatus.changesNeeded => 'Changes needed',
        TaskStatus.done => 'Done',
      };
}

enum Priority { low, medium, high }

extension PriorityX on Priority {
  String get label => switch (this) {
        Priority.low => 'Low',
        Priority.medium => 'Medium',
        Priority.high => 'High',
      };
}

class Task {
  Task({
    required this.id,
    required this.title,
    required this.linked,
    this.description = '',
    required this.assignee,
    this.status = TaskStatus.todo,
    this.priority = Priority.medium,
    required this.due,
    this.draftId,
  });

  final String id;
  String title;
  String linked;
  String description;
  Assignee assignee;
  TaskStatus status;
  Priority priority;
  DateTime due;

  /// When set, the task's "Source check" is the linked draft's source check.
  String? draftId;

  bool get isDone => status == TaskStatus.done;
}

enum DraftStage { idea, drafting, review, approved }

extension DraftStageX on DraftStage {
  String get label => switch (this) {
        DraftStage.idea => 'Idea',
        DraftStage.drafting => 'Drafting',
        DraftStage.review => 'In review',
        DraftStage.approved => 'Approved',
      };
}

class Draft {
  Draft({
    required this.id,
    required this.title,
    required this.stage,
    required this.owner,
    required this.meta,
    this.excerpt = '',
    this.version = 'v1',
    this.sources = const [],
    List<bool>? checks,
  }) : checks = checks ?? List<bool>.filled(sources.length, false);

  final String id;
  String title;
  DraftStage stage;
  String owner;
  String meta;
  String excerpt;
  String version;
  final List<String> sources;
  final List<bool> checks;

  int get checkedCount => checks.where((c) => c).length;
  bool get sourcesComplete => sources.isNotEmpty && checkedCount == sources.length;
}

enum ActivityKind { draft, video, task, person }

class Activity {
  const Activity(this.kind, this.title, this.detail, this.time);
  final ActivityKind kind;
  final String title;
  final String detail;
  final String time;
}

class Brief {
  Brief(this.title, this.meta, this.status);
  String title;
  String meta;
  String status;
}

class MediumRun {
  MediumRun(this.draftId);
  final String draftId;
  int stage = 1; // 1..5
  int seconds = 0;
  double get progress => stage / 5;
}

enum YtRunPhase { idle, running, failed, succeeded }

// -------------------------------------------------------------------- state

class WorkspaceState extends ChangeNotifier {
  WorkspaceState() {
    _seed();
  }

  static final DateTime sampleDay = DateTime(2026, 10, 19);
  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  final DateTime _appStart = DateTime.now();
  int _nextId = 100;
  String _id(String p) => '$p${_nextId++}';

  // ----------------------------------------------------------------- session

  bool signedIn = false;
  bool loading = false;
  String? postSignInRoute;
  Timer? _loadingTimer;

  /// Simulated sign-in. Accepts any well-formed email and non-empty password.
  Future<bool> signIn(String email, String password) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email.trim()) &&
        password.isNotEmpty;
    if (!ok) return false;
    signedIn = true;
    loading = true;
    notifyListeners();
    _loadingTimer?.cancel();
    _loadingTimer = Timer(const Duration(milliseconds: 1600), () {
      loading = false;
      notifyListeners();
    });
    return true;
  }

  // The owner API key for backend calls lives in memory only: never persisted, logged or put in a URL.
  String? _ownerApiKey;
  String? get ownerApiKey => _ownerApiKey;
  bool get hasOwnerKey => _ownerApiKey != null;

  void setOwnerApiKey(String value) {
    final v = value.trim();
    _ownerApiKey = v.isEmpty ? null : v;
    notifyListeners();
  }

  void clearOwnerApiKey() {
    _ownerApiKey = null;
    notifyListeners();
  }

  void signOut() {
    signedIn = false;
    _ownerApiKey = null;
    loading = false;
    _loadingTimer?.cancel();
    cancelMediumRun(log: false);
    _ytTimer?.cancel();
    ytPhase = YtRunPhase.idle;
    notifyListeners();
  }

  // ------------------------------------------------------------------- time

  /// Virtual clock that starts at 10:42 on the sample day.
  String get stamp {
    final t = DateTime(2026, 10, 19, 10, 42)
        .add(DateTime.now().difference(_appStart));
    return _hm(t);
  }

  static String _hm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  static bool isSampleDay(DateTime d) =>
      d.year == sampleDay.year && d.month == sampleDay.month && d.day == sampleDay.day;

  static String dueLabel(DateTime d) =>
      isSampleDay(d) ? 'Today · ${_hm(d)}' : '${d.day} ${_months[d.month - 1]}';

  static String longDate(DateTime d) =>
      '${d.day} ${_months[d.month - 1]} ${d.year} · ${_hm(d)}';

  // ---------------------------------------------------------------- activity

  final List<Activity> activity = [];

  void _log(ActivityKind kind, String title, String detail) {
    activity.insert(0, Activity(kind, title, detail, stamp));
    if (activity.length > 12) activity.removeLast();
  }

  // ------------------------------------------------------------------- tasks

  final List<Task> tasks = [];
  String? selectedTaskId;

  Iterable<Task> get openTasks => tasks.where((t) => !t.isDone);
  Iterable<Task> get completedTasks => tasks.where((t) => t.isDone);

  Task? get selectedTask {
    for (final t in tasks) {
      if (t.id == selectedTaskId) return t;
    }
    return null;
  }

  int openFor(Assignee a) => openTasks.where((t) => t.assignee == a).length;

  void selectTask(String? id) {
    selectedTaskId = id;
    notifyListeners();
  }

  Task addTask({
    required String title,
    required String description,
    required Assignee assignee,
    required DateTime due,
    required Priority priority,
    required String linked,
  }) {
    final t = Task(
      id: _id('t'),
      title: title,
      linked: linked,
      description: description,
      assignee: assignee,
      priority: priority,
      due: due,
    );
    tasks.add(t);
    selectedTaskId = t.id;
    _log(ActivityKind.task, '${assignee.short} assigned: $title',
        linked == 'Personal · Planning' ? 'Added to your task list' : linked);
    notifyListeners();
    return t;
  }

  void toggleTaskDone(Task t) {
    t.status = t.isDone ? TaskStatus.todo : TaskStatus.done;
    if (t.isDone) _log(ActivityKind.task, 'Task completed', t.title);
    notifyListeners();
  }

  void touch() => notifyListeners();

  // --------------------------------------------------------- medium (drafts)

  final List<Draft> drafts = [];
  String? selectedDraftId;
  DraftStage? stageFilter;
  MediumRun? mediumRun;
  Timer? _mediumTimer;

  Draft? draftById(String? id) {
    for (final d in drafts) {
      if (d.id == id) return d;
    }
    return null;
  }

  Draft? get selectedDraft => draftById(selectedDraftId);

  int countStage(DraftStage s) => drafts.where((d) => d.stage == s).length;

  void selectDraft(String id) {
    selectedDraftId = id;
    notifyListeners();
  }

  void setStageFilter(DraftStage? s) {
    stageFilter = s;
    notifyListeners();
  }

  void toggleSourceCheck(Draft d, int i) {
    d.checks[i] = !d.checks[i];
    notifyListeners();
  }

  void approveDraft(Draft d) {
    d.stage = DraftStage.approved;
    d.owner = 'Revath';
    d.meta = '${d.meta.split(' · Updated').first} · Approved $stamp';
    _log(ActivityKind.draft, 'Draft approved', '${d.title} · publishing disabled');
    notifyListeners();
  }

  void requestChanges(Draft d) {
    d.stage = DraftStage.drafting;
    d.owner = 'Medium agent';
    d.version = 'v${(int.tryParse(d.version.substring(1)) ?? 1) + 1}';
    _log(ActivityKind.person, 'Revath requested revisions', d.title);
    notifyListeners();
  }

  void addIdea(String title) {
    final d = Draft(
      id: _id('d'),
      title: title,
      stage: DraftStage.idea,
      owner: 'Medium agent',
      meta: 'Topic brief · Research not started',
    );
    drafts.add(d);
    selectedDraftId = d.id;
    _log(ActivityKind.draft, 'New article brief added', title);
    notifyListeners();
  }

  void startMediumRun(Draft d) {
    if (mediumRun != null) return;
    mediumRun = MediumRun(d.id);
    _mediumTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final run = mediumRun;
      if (run == null) return;
      run.seconds++;
      if (run.seconds % 4 == 0) run.stage++;
      if (run.stage > 5) {
        _finishMediumRun(run);
      } else {
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void _finishMediumRun(MediumRun run) {
    _mediumTimer?.cancel();
    final d = draftById(run.draftId);
    mediumRun = null;
    if (d != null) {
      d.stage = DraftStage.review;
      d.owner = 'Revath';
      d.meta = '${d.meta.split(' · ').first} · Updated $stamp';
      _log(ActivityKind.draft, 'Medium draft moved to review',
          '${d.title} · simulated run complete');
    }
    notifyListeners();
  }

  void cancelMediumRun({bool log = true}) {
    _mediumTimer?.cancel();
    final run = mediumRun;
    mediumRun = null;
    if (log && run != null) {
      final d = draftById(run.draftId);
      _log(ActivityKind.draft, 'Simulation cancelled', d?.title ?? '');
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- youtube

  final List<Brief> topics = [];
  final List<Brief> scripts = [];
  String videoVersion = 'v1';
  bool videoApproved = false;
  YtRunPhase ytPhase = YtRunPhase.idle;
  double ytProgress = 0;
  int _ytAttempts = 0;
  Timer? _ytTimer;

  bool get videoAwaitingApproval => !videoApproved;

  int get videoCount =>
      topics.length + scripts.length + 1; // +1 for the approval item

  void approveVideo() {
    videoApproved = true;
    _log(ActivityKind.video, 'Video approved',
        'From prompt to pipeline · moved to ready queue');
    notifyListeners();
  }

  void requestVideoChanges() {
    videoApproved = false;
    if (scripts.isNotEmpty) scripts.first.status = 'Changes requested';
    _log(ActivityKind.person, 'Revath requested video changes',
        'From prompt to pipeline');
    notifyListeners();
  }

  void addTopic(String title) {
    topics.add(Brief(title, 'Research brief · YouTube agent', 'Researching'));
    _log(ActivityKind.video, 'New video brief added', title);
    notifyListeners();
  }

  void startYtRun() {
    if (ytPhase == YtRunPhase.running) return;
    // A fresh simulation always fails once first, then recovers on retry.
    ytPhase = YtRunPhase.running;
    ytProgress = 0;
    _ytAttempts = 0;
    _runYtTimer();
    notifyListeners();
  }

  void retryYtRun() {
    ytPhase = YtRunPhase.running;
    _runYtTimer();
    notifyListeners();
  }

  void _runYtTimer() {
    _ytTimer?.cancel();
    final failAt = _ytAttempts == 0 ? 62.0 : 100.0;
    _ytTimer = Timer.periodic(const Duration(milliseconds: 400), (t) {
      ytProgress = (ytProgress + 5).clamp(0, failAt).toDouble();
      if (ytProgress >= failAt) {
        t.cancel();
        _ytAttempts++;
        if (failAt < 100) {
          ytPhase = YtRunPhase.failed;
          _log(ActivityKind.video, 'Simulated preview failed',
              'Missing demo visual · retry available');
        } else {
          ytPhase = YtRunPhase.succeeded;
          videoVersion = 'v2';
          videoApproved = false;
          _log(ActivityKind.video, 'Preview v2 assembled',
              'From prompt to pipeline · awaiting approval');
        }
      }
      notifyListeners();
    });
  }

  void dismissYtRun() {
    ytPhase = YtRunPhase.idle;
    ytProgress = 0;
    notifyListeners();
  }

  // --------------------------------------------------------------- derived

  int get itemsInProgress =>
      drafts.where((d) => d.stage != DraftStage.approved).length + videoCount;

  int get reviewDrafts => countStage(DraftStage.review);

  int get awaitingReview => reviewDrafts + (videoAwaitingApproval ? 1 : 0);

  // ------------------------------------------------------------------- seed

  void _seed() {
    DateTime at(int day, [int h = 12, int m = 0]) => DateTime(2026, 10, day, h, m);

    tasks.addAll([
      Task(
        id: 't1',
        title: 'Review RAG article sources',
        linked: 'Medium · Evaluating a RAG pipeline',
        description:
            'Check that each reference supports the draft’s claims. Flag unsupported statements before the article can move to approval.',
        assignee: Assignee.owner,
        status: TaskStatus.inProgress,
        priority: Priority.high,
        due: at(19, 14),
        draftId: 'd1',
      ),
      Task(
        id: 't2',
        title: 'Approve final video preview',
        linked: 'YouTube · From prompt to pipeline',
        description:
            'Review the script, sources and final video before moving this sample to the ready queue.',
        assignee: Assignee.owner,
        priority: Priority.high,
        due: at(19, 16),
      ),
      Task(
        id: 't3',
        title: 'Revise evaluation script',
        linked: 'YouTube · Evaluating an AI agent',
        assignee: Assignee.youtube,
        status: TaskStatus.changesNeeded,
        due: at(20),
      ),
      Task(
        id: 't4',
        title: 'Collect evaluation references',
        linked: 'Medium · Research & sources',
        assignee: Assignee.medium,
        status: TaskStatus.inProgress,
        due: at(20),
      ),
      Task(
        id: 't5',
        title: 'Draft the model cards article',
        linked: 'Medium · A practical guide to model cards',
        assignee: Assignee.medium,
        due: at(21),
      ),
      Task(
        id: 't6',
        title: 'Source visuals for the explainer',
        linked: 'YouTube · Production assets',
        assignee: Assignee.youtube,
        due: at(21),
      ),
      Task(
        id: 't7',
        title: 'Synthesize the agent memory brief',
        linked: 'Medium · Topic research',
        assignee: Assignee.medium,
        due: at(22),
      ),
      Task(
        id: 't8',
        title: 'Set next week’s editorial priorities',
        linked: 'Personal · Planning',
        assignee: Assignee.owner,
        due: at(23),
      ),
      Task(
        id: 't9',
        title: 'Outline the model cards article',
        linked: 'Medium · A practical guide to model cards',
        assignee: Assignee.medium,
        status: TaskStatus.done,
        due: at(18),
      ),
      Task(
        id: 't10',
        title: 'Choose the next video topic',
        linked: 'YouTube · Topic research',
        assignee: Assignee.owner,
        status: TaskStatus.done,
        due: at(17),
      ),
    ]);
    selectedTaskId = 't1';

    drafts.addAll([
      Draft(
        id: 'd1',
        title: 'Evaluating a RAG pipeline',
        stage: DraftStage.review,
        owner: 'Revath',
        meta: '1,240 words · 3 sources · Updated 10:42',
        excerpt:
            'A useful evaluation starts with a question: what does a good answer look like? Separate retrieval quality from response quality, then make room for human judgment.',
        version: 'v2',
        sources: const [
          'Retrieval evaluation reference',
          'Response quality reference',
          'Human review reference',
        ],
        checks: [true, true, false],
      ),
      Draft(
        id: 'd2',
        title: 'Where human review belongs',
        stage: DraftStage.review,
        owner: 'Revath',
        meta: '980 words · 4 sources · Updated 09:15',
        excerpt:
            'Automation is most useful when it is clear what a person still decides. Mark the points in a workflow where judgment, context or accountability cannot be delegated.',
        version: 'v1',
        sources: const [
          'Review policy reference',
          'Escalation study',
          'Audit trail guideline',
          'Oversight practice note',
        ],
        checks: [true, true, false, false],
      ),
      Draft(
        id: 'd3',
        title: 'A practical guide to model cards',
        stage: DraftStage.drafting,
        owner: 'Medium agent',
        meta: '640 words · Outline complete',
        excerpt:
            'Model cards make a model’s intended use, limits and evaluation visible. This outline covers what to document, who reads it and how to keep it current.',
        version: 'v1',
      ),
      Draft(
        id: 'd4',
        title: 'Small experiments with agent memory',
        stage: DraftStage.idea,
        owner: 'Medium agent',
        meta: 'Topic brief · Research not started',
        excerpt:
            'A short brief exploring how little memory an agent needs to be useful, and what it costs to remember too much.',
      ),
    ]);
    selectedDraftId = 'd1';

    topics.add(Brief('When should an agent ask for help?', 'Research brief · YouTube agent', 'Researching'));
    scripts.add(Brief('Evaluating an AI agent', 'Script · 1,050 words · YouTube agent', 'Changes requested'));

    activity.addAll(const [
      Activity(ActivityKind.draft, 'Medium draft moved to review',
          'Evaluating a RAG pipeline · sources attached', '10:42'),
      Activity(ActivityKind.video, 'Video render prepared for approval',
          'From prompt to pipeline · 06:24 preview', '10:15'),
      Activity(ActivityKind.task, 'Research task assigned to Medium agent',
          'Collect references for model evaluation', '09:30'),
      Activity(ActivityKind.person, 'Revath requested script revisions',
          'Add an example and clarify limitations', '09:05'),
    ]);
  }

  @override
  void dispose() {
    _loadingTimer?.cancel();
    _mediumTimer?.cancel();
    _ytTimer?.cancel();
    super.dispose();
  }
}

/// Provides [WorkspaceState] to the whole app.
class WorkspaceScope extends InheritedNotifier<WorkspaceState> {
  const WorkspaceScope({
    super.key,
    required WorkspaceState state,
    required super.child,
  }) : super(notifier: state);

  /// Rebuilds the caller when state changes.
  static WorkspaceState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WorkspaceScope>()!.notifier!;

  /// Reads without subscribing.
  static WorkspaceState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<WorkspaceScope>()!.widget
              as WorkspaceScope)
          .notifier!;
}
