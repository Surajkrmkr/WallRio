import 'dart:io';

import 'package:wallrio/services/premium/pro_cards.dart';
import 'package:wallrio/ui/widgets/pro_card.dart';
import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wallrio/model/export.dart';
import 'package:wallrio/provider/export.dart';
import 'package:wallrio/services/export.dart';
import 'package:wallrio/ui/widgets/export.dart';

class GridPage extends StatefulWidget {
  final String categoryName;
  final List<Walls?> walls;
  final bool isSearchMode;
  final Collections? collection;
  const GridPage({
    super.key,
    required this.categoryName,
    required this.walls,
    this.isSearchMode = false,
    this.collection,
  });

  @override
  State<GridPage> createState() => _GridPageState();
}

class _GridPageState extends State<GridPage> {
  final TextEditingController textEditingController = TextEditingController();
  final ScrollController scrollController = ScrollController();

  @override
  void initState() {
    textEditingController.text = widget.categoryName;
    if (widget.isSearchMode && widget.categoryName.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Provider.of<WallRio>(
          context,
          listen: false,
        ).onSearchTap(widget.categoryName);
      });
    }
    scrollController.addListener(() {
      if (scrollController.position.pixels >=
          scrollController.position.maxScrollExtent - 500) {
        Provider.of<WallRio>(context, listen: false).loadMore();
      }
    });
    super.initState();
  }

  bool _hasAccessToCollection() {
    if (widget.collection == null) return true;
    if (UserProfile.hasCollectionAccess) return true;

    final progression = Provider.of<ProgressionProvider>(
      context,
      listen: false,
    );
    final subProvider = Provider.of<SubscriptionProvider>(
      context,
      listen: false,
    );

    final isRedeemed = progression.isCollectionUnlocked(
      widget.collection!.productId,
    );
    final shortId = widget.collection!.productId.split('.').last;
    final isPurchased =
        subProvider.purchasedCollections.contains(
          widget.collection!.productId,
        ) ||
        subProvider.purchasedCollections.contains(shortId);

    return isRedeemed || isPurchased;
  }

  void _showUnlockBottomSheet() {
    CNBottomSheet.show(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      showDragHandle: Platform.isIOS,
      builder: (context) =>
          CollectionUnlockSheet(collection: widget.collection!),
    );
  }

  void _onLongPressHandler(BuildContext context, dynamic model) {
    if (!_hasAccessToCollection()) {
      _showUnlockBottomSheet();
      return;
    }
    CNBottomSheet.show(
      context: context,
      isScrollControlled: true,
      enableDrag: true,
      showDragHandle: Platform.isIOS,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(25)),
      ),
      builder: (context) => ImageBottomSheet(wallModel: model),
    );
  }

  void _onTapHandler(BuildContext context, dynamic model) {
    if (!_hasAccessToCollection()) {
      _showUnlockBottomSheet();
      return;
    }
    final provider = Provider.of<WallRio>(context, listen: false);
    WallpaperRoute.open(
      context,
      items: widget.isSearchMode ? provider.queryWallList : widget.walls,
      initial: model,
    );
  }

  void _cancelSearchBar(BuildContext context) {
    textEditingController.clear();
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          controller: scrollController,
          slivers: [
            widget.isSearchMode
                ? _buildSearchBarUI()
                : SliverAppBarWidget(
                    showLogo: false,
                    showSearchBtn: false,
                    text: widget.categoryName,
                    showBackBtn: true,
                  ),
            _buildListUI(context),
          ],
        ),
      ),
    );
  }

  List<List<dynamic>> _buildItemList(List<Walls?> walls, int columnsCount) {
    final allGridItems = <dynamic>[];

    for (int i = 0; i < walls.length; i++) {
      if (walls[i] != null) {
        allGridItems.add(walls[i]);
      }
    }

    final rows = <List<dynamic>>[];
    for (int i = 0; i < allGridItems.length; i += columnsCount) {
      final end = (i + columnsCount).clamp(0, allGridItems.length);
      rows.add(allGridItems.sublist(i, end));
    }
    return rows;
  }

  List<dynamic> _buildFeedItems(List<Walls?> walls, int columnsCount) {
    final rows = _buildItemList(walls, columnsCount);
    final feed = <dynamic>[];
    for (int i = 0; i < rows.length; i++) {
      feed.add(rows[i]);
      if (!UserProfile.plusMember &&
          (i + 1) % 3 == 0 &&
          (i + 1) < rows.length) {
        feed.add('INLINE_BANNER_AD');
      }
    }
    return ProCards.insert(feed, isPro: UserProfile.plusMember);
  }

  Widget _buildListUI(BuildContext context) {
    final columnsCount = ResponsiveHelper.getGridCrossAxisCount(context);
    return SliverPadding(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 24),
      sliver: Consumer<WallRio>(
        builder: (context, provider, _) {
          final walls = widget.isSearchMode
              ? List<Walls?>.from(provider.queryWallList)
              : widget.walls;

          final pagedWalls = walls.length > provider.visibleCount
              ? walls.sublist(0, provider.visibleCount)
              : walls;

          final feedItems = _buildFeedItems(pagedWalls, columnsCount);
          return SliverList(
            delegate: SliverChildBuilderDelegate(childCount: feedItems.length, (
              context,
              index,
            ) {
              final item = feedItems[index];
              if (item == 'INLINE_BANNER_AD') {
                return const InlineBannerAdWidget(
                  screenName: 'GridPage',
                  placementName: 'GridChunkBanner',
                );
              }
              if (item == ProCards.marker) {
                return ProFeedCard(
                  source: widget.isSearchMode
                      ? 'grid_card_search'
                      : 'grid_card_category',
                );
              }
              return _buildWallRow(
                item as List<dynamic>,
                columnsCount,
                context,
              );
            }),
          );
        },
      ),
    );
  }

  Widget _buildWallRow(
    List<dynamic> rowItems,
    int columnsCount,
    BuildContext context,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (int i = 0; i < columnsCount; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: i < rowItems.length && rowItems[i] != null
                  ? AspectRatio(
                      aspectRatio: 0.55,
                      child: rowItems[i] is Walls
                          ? _buildCard(rowItems[i] as Walls, context)
                          : const SponsoredAdCard(),
                    )
                  : const SizedBox(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCard(Walls wall, BuildContext context) {
    return Hero(
      tag: wall.url,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CNImage(imageUrl: wall.thumbnail),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => _onTapHandler(context, wall),
                onLongPress: () => _onLongPressHandler(context, wall),
                splashColor: blackColor.withValues(alpha: 0.3),
              ),
            ),
            VerifyIconWidget(visibility: !wall.isPremium),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchBarUI() {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 20),
        child: Consumer<WallRio>(
          builder: (context, provider, _) {
            return TextFormField(
              controller: textEditingController,
              cursorColor: Theme.of(context).primaryColorLight,
              cursorWidth: 3,
              cursorRadius: const Radius.circular(10),
              onTap: () {
                provider.clearSelectedTags();
                scrollController.animateTo(
                  0,
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeInOut,
                );
              },
              onChanged: (query) => provider.onSearchTap(query),
              autofocus: true,
              decoration: InputDecoration(
                filled: true,
                fillColor: Theme.of(
                  context,
                ).primaryColorLight.withValues(alpha: 0.05),
                hintText: 'Search by wall name, tags, etc',
                hintStyle: const TextStyle(fontSize: 14),
                suffixIcon: IconButton(
                  onPressed: textEditingController.text.isNotEmpty
                      ? () {
                          provider.resetToDefault();
                          _cancelSearchBar(context);
                        }
                      : null,
                  icon: Icon(
                    textEditingController.text.isNotEmpty
                        ? Icons.cancel
                        : Icons.search_rounded,
                  ),
                ),
                prefixIcon: BackBtnWidget(
                  color: Theme.of(context).primaryColorLight,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 25),
                hoverColor: blackColor.withValues(alpha: 0.05),
                border: const OutlineInputBorder(
                  borderSide: BorderSide.none,
                  borderRadius: BorderRadius.all(Radius.circular(100)),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
