import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

// =================== TIMER MODE ENUM ===================
enum TimerMode { focus, shortBreak, longBreak }

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // ================= TIMER VARIABLES =================
  int _minutes = 25;
  int _seconds = 0;
  bool _isRunning = false;
  Timer? _timer;
  TimerMode _currentMode = TimerMode.focus;
  double _progress = 1.0; // 1.0 = full circle
  DateTime? _endTime;

  // Store remaining seconds per mode
  Map<TimerMode, int> _pausedSeconds = {
    TimerMode.focus: 25 * 60,
    TimerMode.shortBreak: 5 * 60,
    TimerMode.longBreak: 15 * 60,
  };

  // Firestore user reference
  late final DocumentReference userRef;

  @override
  void initState() {
    super.initState();
    userRef = FirebaseFirestore.instance
        .collection('users')
        .doc(FirebaseAuth.instance.currentUser!.uid);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // ================= TIMER FUNCTIONS =================
  void _startTimer() {
    if (_isRunning) return;
    setState(() => _isRunning = true);

    final remaining = _pausedSeconds[_currentMode]!;
    _endTime ??= DateTime.now().add(Duration(seconds: remaining));

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final diff = _endTime!.difference(DateTime.now());
      final secondsLeft = diff.inSeconds;

      if (secondsLeft <= 0) {
        _stopTimer();
        setState(() {
          _minutes = 0;
          _seconds = 0;
          _progress = 0.0;
          _pausedSeconds[_currentMode] = _getModeTotalSeconds(_currentMode);
        });

        // ✅ Increment session only for focus mode
        if (_currentMode == TimerMode.focus) {
          incrementSession();
        }
      } else {
        setState(() {
          _minutes = secondsLeft ~/ 60;
          _seconds = secondsLeft % 60;
          _progress = secondsLeft / _getModeTotalSeconds(_currentMode);
          _pausedSeconds[_currentMode] = secondsLeft;
        });
      }
    });
  }

  void _pauseTimer() {
    _timer?.cancel();
    setState(() => _isRunning = false);
    _endTime = null;
  }

  void _resetTimer() {
    _timer?.cancel();
    setState(() {
      _isRunning = false;
      _endTime = null;
      _pausedSeconds[_currentMode] = _getModeTotalSeconds(_currentMode);
      final totalSeconds = _pausedSeconds[_currentMode]!;
      _minutes = totalSeconds ~/ 60;
      _seconds = totalSeconds % 60;
      _progress = 1.0;
    });
  }

  void _stopTimer() {
    _timer?.cancel();
    setState(() => _isRunning = false);
  }

  void _changeMode(TimerMode mode) {
    if (_currentMode == mode) return;

    if (_isRunning) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Stop current timer before switching modes'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    setState(() {
      _currentMode = mode;
      final totalSeconds = _pausedSeconds[_currentMode]!;
      _minutes = totalSeconds ~/ 60;
      _seconds = totalSeconds % 60;
      _progress = totalSeconds / _getModeTotalSeconds(_currentMode);
      _endTime = null;
    });
  }

  int _getModeTotalSeconds(TimerMode mode) {
    switch (mode) {
      case TimerMode.focus:
        return 25 * 60;
      case TimerMode.shortBreak:
        return 5 * 60;
      case TimerMode.longBreak:
        return 15 * 60;
    }
  }

  String get _timeString =>
      '${_minutes.toString().padLeft(2, '0')}:${_seconds.toString().padLeft(2, '0')}';

  // ================= FIRESTORE FUNCTION =================
  Future<void> incrementSession() async {
  final doc = await userRef.get();
  if (!doc.exists) return;

  final data = doc.data() as Map<String, dynamic>;

  int todaySessions = data['todaySessions'] ?? 0;
  int todayFocusMinutes = data['todayFocusMinutes'] ?? 0;

  // Ensure 7-day array
  List<int> last7 = List<int>.filled(7, 0);
  if (data['last7DaysSessions'] != null) {
    List<dynamic> raw = data['last7DaysSessions'];
    for (int i = 0; i < raw.length && i < 7; i++) {
      last7[i] = raw[i] as int;
    }
  }

  // 🔥 TODAY = index 6
  last7[6] += 1;

  await userRef.update({
    'todaySessions': todaySessions + 1,
    'todayFocusMinutes': todayFocusMinutes + 25,
    'last7DaysSessions': last7,
  });
}

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 32,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Mode selector
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _ModeChip(
                          label: 'Focus',
                          selected: _currentMode == TimerMode.focus,
                          onTap: () => _changeMode(TimerMode.focus),
                        ),
                        const SizedBox(width: 8),
                        _ModeChip(
                          label: 'Short break',
                          selected: _currentMode == TimerMode.shortBreak,
                          onTap: () => _changeMode(TimerMode.shortBreak),
                        ),
                        const SizedBox(width: 8),
                        _ModeChip(
                          label: 'Long break',
                          selected: _currentMode == TimerMode.longBreak,
                          onTap: () => _changeMode(TimerMode.longBreak),
                        ),
                      ],
                    ),
                    const SizedBox(height: 32),

                    // Timer display
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 180,
                          height: 180,
                          child: CircularProgressIndicator(
                            value: _progress,
                            strokeWidth: 6,
                            color: theme.colorScheme.primary,
                            backgroundColor:
                                theme.colorScheme.outlineVariant.withOpacity(0.3),
                          ),
                        ),
                        Text(
                          _timeString,
                          style: theme.textTheme.displayMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),
                    Text(
                      'Deep work in progress',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 32),

                    // Buttons
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        FilledButton(
                          onPressed: _isRunning ? null : _startTimer,
                          child: const Text('Start'),
                        ),
                        FilledButton(
                          onPressed: _isRunning ? _pauseTimer : null,
                          child: const Text('Pause'),
                        ),
                        FilledButton(
                          onPressed: _resetTimer,
                          child: const Text('Reset'),
                        ),
                      ],
                    ),

                    const SizedBox(height: 24),
                    // Footer stats
                    // Footer stats with real-time data
StreamBuilder<DocumentSnapshot>(
  stream: userRef.snapshots(),
  builder: (context, snapshot) {
    int todaySessions = 0;
    int todayFocus = 0;

    if (snapshot.hasData && snapshot.data!.exists) {
      final data = snapshot.data!.data() as Map<String, dynamic>;
      todaySessions = data['todaySessions'] ?? 0;
      todayFocus = data['todayFocusMinutes'] ?? 0;
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        _FooterStat(label: 'Today', value: '$todaySessions sessions'),
        _FooterStat(label: 'Focus', value: '$todayFocus min'),
      ],
    );
  },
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

// ------------------ Helper widgets ------------------
class _ModeChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _ModeChip({required this.label, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: selected
              ? theme.colorScheme.primary.withOpacity(0.1)
              : Colors.transparent,
          border: Border.all(color: theme.colorScheme.outlineVariant),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _FooterStat extends StatelessWidget {
  final String label;
  final String value;

  const _FooterStat({required this.label, required this.value, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
