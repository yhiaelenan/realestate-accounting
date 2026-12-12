import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../auth/data/user_profile.dart';
import '../auth/logic/auth_cubit.dart';
import '../projects/data/projects_repository.dart';
import '../projects/logic/projects_cubit.dart';
import '../projects/presentation/projects_screen.dart';
import '../review/logic/review_cubit.dart';
import '../review/presentation/review_screen.dart';
import '../sales/data/sales_repository.dart';
import '../sales/logic/sales_cubits.dart';
import '../sales/presentation/customers_screen.dart';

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
  Widget build(BuildContext context) {
    final repo = context.read<ProjectsRepository>();
    final sales = context.read<SalesRepository>();
    final isReviewer = widget.user.isReviewer;

    return RepositoryProvider.value(
      value: widget.user,
      child: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => ProjectsCubit(repo)..load()),
          BlocProvider(create: (_) => CustomersCubit(sales)..load()),
          if (isReviewer) BlocProvider(create: (_) => ReviewCubit(repo, sales)..load()),
        ],
        child: Builder(builder: (context) {
          final pages = <Widget>[
            const ProjectsScreen(),
            const CustomersScreen(),
            if (isReviewer) const ReviewScreen(),
            _AccountPage(user: widget.user),
          ];
          return Scaffold(
            body: IndexedStack(index: _index, children: pages),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _index,
              onDestinationSelected: (i) {
                setState(() => _index = i);
                // تحديث البيانات لما يرجع للتاب
                if (i == 0) context.read<ProjectsCubit>().load();
                if (i == 1) context.read<CustomersCubit>().load();
                if (isReviewer && i == 2) context.read<ReviewCubit>().load();
              },
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.apartment_outlined),
                  selectedIcon: Icon(Icons.apartment),
                  label: 'المشاريع',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(Icons.people),
                  label: 'العملاء',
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
                  icon: Icon(Icons.person_outline),
                  selectedIcon: Icon(Icons.person),
                  label: 'حسابي',
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _AccountPage extends StatelessWidget {
  final UserProfile user;
  const _AccountPage({required this.user});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حسابي')),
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
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text('تسجيل خروج', style: TextStyle(color: Colors.red)),
              onTap: () => context.read<AuthCubit>().signOut(),
            ),
          ),
        ],
      ),
    );
  }
}
