import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/update_checker.dart';
import '../../core/version.dart';
import '../auth/data/user_profile.dart';
import '../auth/logic/auth_cubit.dart';
import '../parties/data/parties_repository.dart';
import '../parties/presentation/parties_screen.dart';
import '../projects/data/projects_repository.dart';
import '../projects/logic/projects_cubit.dart';
import '../projects/presentation/projects_screen.dart';
import '../reports/data/reports_repository.dart';
import '../reports/logic/dashboard_cubit.dart';
import '../reports/presentation/home_screen.dart';
import '../reports/presentation/reports_screen.dart';
import '../review/logic/review_cubit.dart';
import '../review/presentation/review_screen.dart';
import '../sales/data/sales_repository.dart';
import '../sales/logic/sales_cubits.dart';
import '../sales/presentation/customers_screen.dart';
import '../treasury/data/treasury_repository.dart';
import '../treasury/logic/treasury_cubit.dart';
import '../treasury/presentation/treasury_screen.dart';

/// الشاشة الرئيسية بعد الدخول: تابات تحت حسب دور المستخدم
class HomeShell extends StatefulWidget {
  final UserProfile user;
  const HomeShell({super.key, required this.user});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkForUpdate(context);
    });
  }

  /// بيروح لتاب ويحدّث بياناته
  void _go(BuildContext context, int i) {
    setState(() => _index = i);
    if (i == 0) context.read<DashboardCubit>().load();
    if (i == 1) context.read<CustomersCubit>().load();
    if (i == 2) context.read<TreasuryCubit>().load();
    if (widget.user.isReviewer && i == 3) context.read<ReviewCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.read<ProjectsRepository>();
    final sales = context.read<SalesRepository>();
    final treasury = context.read<TreasuryRepository>();
    final parties = context.read<PartiesRepository>();
    final reports = context.read<ReportsRepository>();
    final isReviewer = widget.user.isReviewer;

    return RepositoryProvider.value(
      value: widget.user,
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => DashboardCubit(reports)..load()),
          BlocProvider(create: (_) => ProjectsCubit(repo)..load()),
          BlocProvider(create: (_) => CustomersCubit(sales)..load()),
          BlocProvider(create: (_) => TreasuryCubit(treasury)..load()),
          if (isReviewer) BlocProvider(create: (_) => ReviewCubit(repo, sales, treasury, parties)..load()),
        ],
        child: Builder(builder: (context) {
          final pages = <Widget>[
            HomeScreen(
              onOpenCustomers: () => _go(context, 1),
              onOpenTreasury: () => _go(context, 2),
              onOpenReview: isReviewer ? () => _go(context, 3) : null,
            ),
            const CustomersScreen(),
            const TreasuryScreen(),
            if (isReviewer) const ReviewScreen(),
            _MorePage(user: widget.user),
          ];
          return Scaffold(
            body: IndexedStack(index: _index, children: pages),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) => _go(context, i),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home),
                  label: 'الرئيسية',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'العملاء',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.account_balance_wallet_outlined),
                  selectedIcon: Icon(Icons.account_balance_wallet),
                  label: 'الخزنة',
                ),
                if (isReviewer)
                  NavigationDestination(
                    icon: BlocBuilder<ReviewCubit, ReviewState>(
                      builder: (_, s) => Badge(
                        isLabelVisible: s.total > 0,
                        label: Text('${s.total}'),
                        child: const Icon(Icons.fact_check_outlined),
                      ),
                    ),
                    selectedIcon: const Icon(Icons.fact_check),
                    label: 'المراجعة',
                  ),
                const NavigationDestination(
                  icon: Icon(Icons.menu),
                  selectedIcon: Icon(Icons.menu_open),
                  label: 'المزيد',
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _MorePage extends StatelessWidget {
  final UserProfile user;
  const _MorePage({required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('المزيد')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(user.fullName),
              subtitle: Text(user.roleLabel),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.apartment_outlined),
              title: const Text('المشاريع والوحدات'),
              subtitle: const Text('المشاريع وكل وحدة وحالة بيعها'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () {
                final cubit = context.read<ProjectsCubit>()..load();
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => MultiRepositoryProvider(
                      providers: [
                        RepositoryProvider.value(value: user),
                        RepositoryProvider.value(value: context.read<ProjectsRepository>()),
                      ],
                      child: BlocProvider.value(value: cubit, child: const ProjectsScreen()),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.bar_chart_rounded),
              title: const Text('التقارير'),
              subtitle: const Text('المتأخرات • كشف الخزنة • المشاريع • Excel'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, ReportsScreen.route(context)),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.engineering_outlined),
              title: const Text('المقاولين والموردين'),
              subtitle: const Text('المستخلصات والفواتير والدفعات'),
              trailing: const Icon(Icons.chevron_left),
              onTap: () => Navigator.push(context, PartiesScreen.route(context)),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text('تسجيل خروج', style: TextStyle(color: Colors.red)),
              onTap: () => context.read<AuthCubit>().signOut(),
            ),
          ),
          const SizedBox(height: 16),
          const Text('حسابات أجياد • نسخة $appVersion', textAlign: TextAlign.center, style: TextStyle(color: Colors.black38, fontSize: 12)),
        ],
      ),
    );
  }
}
