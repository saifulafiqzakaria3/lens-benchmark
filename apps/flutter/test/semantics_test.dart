import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoTabBar;
import 'package:flutter_test/flutter_test.dart';
import 'package:lens_flutter/feed.dart';
import 'package:lens_flutter/main.dart';
import 'package:lens_flutter/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('tab and like identifiers survive semantics merging', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: LikeButton(
              index: 3,
              author: 'Jane Doe',
              liked: false,
              colors: LensColors.light,
              onToggle: () {},
            ),
          ),
          bottomNavigationBar: CupertinoTabBar(
            items: TabShell.items(),
            onTap: (_) {},
          ),
        ),
      ),
    );
    for (final id in ['tab_feed', 'tab_lab', 'feed_like_3']) {
      expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
    }
    expect(find.bySemanticsLabel('Like photo by Jane Doe'), findsOneWidget);
    handle.dispose();
  });
}
