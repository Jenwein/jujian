import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../strings/compare.dart';
import '../widgets/common.dart';

/// 搜索页。没有启用数据源时说明数据源是什么。
class SearchPage extends StatelessWidget {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    return EmptyHint(
      icon: Icons.travel_explore,
      title: SSearch.title,
      lines: const [SSearch.what, SSearch.how, SSearch.now],
      action: FilledButton.tonal(
        onPressed: () => context.go('/library'),
        child: const Text(SSearch.goLibrary),
      ),
    );
  }
}
