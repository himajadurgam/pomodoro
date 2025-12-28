import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:syncfusion_flutter_charts/charts.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  final User? user = FirebaseAuth.instance.currentUser;
  late final DocumentReference userRef;

  @override
  void initState() {
    super.initState();
    if (user != null) {
      userRef =
          FirebaseFirestore.instance.collection('users').doc(user!.uid);
    }
  }

  // Convert last7DaysSessions to chart data (sessions)
  List<DaySession> _createChartData(List<int> sessions) {
    final today = DateTime.now();
    // Ensure 7 elements
    List<int> last7 = List<int>.filled(7, 0);
    for (int i = 0; i < sessions.length && i < 7; i++) {
      last7[7 - sessions.length + i] = sessions[i];
    }

    return List.generate(7, (index) {
      DateTime day = today.subtract(Duration(days: 6 - index));
      return DaySession(day: day, sessions: last7[index]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final todayIndex = 6; // last element in last7DaysSessions is today

    return Scaffold(
      backgroundColor: theme.colorScheme.surfaceContainerLowest,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: StreamBuilder<DocumentSnapshot>(
              stream: userRef.snapshots(),
              builder: (context, snapshot) {
                int todaySessions = 0;
                int todayFocus = 0;
                List<int> last7DaysSessions = List.filled(7, 0);

                if (snapshot.hasData && snapshot.data!.exists) {
                  final data = snapshot.data!.data() as Map<String, dynamic>;
                  todaySessions = data['todaySessions'] ?? 0;
                  todayFocus = data['todayFocusMinutes'] ?? 0;
                  List<dynamic> rawSessions =
                      data['last7DaysSessions'] ?? List.filled(7, 0);
                  last7DaysSessions =
                      rawSessions.map((e) => e as int).toList();
                }

                final chartData = _createChartData(last7DaysSessions);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Title
                    Text(
                      'Your Stats',
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),

                    // Today stats row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _FooterStat(
                            label: 'Today', value: '$todaySessions sessions'),
                        _FooterStat(
                            label: 'Focus', value: '$todayFocus min'),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // Sessions graph
                    SizedBox(
  height: 200,
  child: SfCartesianChart(
    primaryXAxis: CategoryAxis(),
    primaryYAxis: NumericAxis(
      minimum: 0,
      maximum: 10, // 🔒 FIXED BAR HEIGHT
      interval: 1,
      isVisible: false,
    ),
    tooltipBehavior: TooltipBehavior(enable: true),
    series: <CartesianSeries>[
      ColumnSeries<DaySession, String>(
        dataSource: chartData,
        xValueMapper: (DaySession s, _) =>
            ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']
                [s.day.weekday - 1],
        yValueMapper: (DaySession s, _) => s.sessions,
        dataLabelSettings: const DataLabelSettings(
          isVisible: true,
          labelAlignment: ChartDataLabelAlignment.top,
        ),
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        spacing: 0.4,
        color: theme.colorScheme.primary,
      ),
    ],
  ),
),

                    const SizedBox(height: 32),

                    // Leaderboard
                    Text(
                      'Leaderboard',
                      style: theme.textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 16),

                    Expanded(
                      child: StreamBuilder<QuerySnapshot>(
                        stream: FirebaseFirestore.instance
                            .collection('users')
                            .orderBy('todaySessions', descending: true)
                            .limit(10)
                            .snapshots(),
                        builder: (context, snapshot) {
                          if (!snapshot.hasData)
                            return const Center(
                                child: CircularProgressIndicator());

                          final docs = snapshot.data!.docs;

                          return ListView.builder(
                            itemCount: docs.length,
                            itemBuilder: (context, index) {
                              final doc = docs[index];
                              final name = doc['name'] ?? 'User';
                              final sessions = doc['todaySessions'] ?? 0;

                              return ListTile(
                                leading: Text('#${index + 1}'),
                                title: Text(name),
                                trailing: Text('$sessions sessions'),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------- DaySession -------------------
class DaySession {
  final DateTime day;
  final int sessions;

  DaySession({required this.day, required this.sessions});
}

// ------------------- Footer -------------------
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
          style: theme.textTheme.labelSmall
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.bodyMedium
              ?.copyWith(fontWeight: FontWeight.w500),
        ),
      ],
    );
  }
}
