part of 'package:general/src/features/games/presentation/games/view/games_page.dart';

class _GamesTabViewBody extends StatefulWidget {
  const _GamesTabViewBody({
    required this.bloc,
    required this.onRefresh,
  });

  final ExploreBloc bloc;
  final Future<void> Function() onRefresh;

  @override
  State<_GamesTabViewBody> createState() => _GamesTabViewBodyState();
}

class _GamesTabViewBodyState extends State<_GamesTabViewBody> {
  late final VideoPlayerController controller;

  @override
  void initState() {
    di<ExploreBloc>().add(const ScrollGameEvent(isScrolled: false));
    controller = VideoPlayerController.asset(GamesAssets.gamesBackground);
    if (!widget.bloc.state.reqStateGamers.isLoaded) {
      widget.bloc.add(const FetchGamersEvent());
    }
    controller.initialize();
    controller.play();
    controller.setLooping(true);
    super.initState();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicatorWidget(
      onRefresh: widget.onRefresh,
      child: _OneHeader(
        child: Stack(
          children: [
            // The video is a dark picture, so on a light page it fades out at the card's sides. Drawn once it has a
            // frame.
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller,
              builder: (_, video, __) => !video.isInitialized || Theme.of(context).brightness != Brightness.dark
                  ? const SizedBox.shrink()
                  : Stack(
                      children: [
                        Container(
                          height: ScreenUtil().screenHeight,
                          width: ScreenUtil().screenWidth,
                          color: ColorManager.scaffoldBg,
                          child: VideoPlayer(controller),
                        ),
                        Container(
                          height: ScreenUtil().screenHeight,
                          width: ScreenUtil().screenWidth,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: AlignmentDirectional.topCenter,
                              end: AlignmentDirectional.bottomCenter,
                              colors: [
                                ColorManager.transparent,
                                ColorManager.transparent,
                                ColorManager.scaffoldBg,
                                ColorManager.scaffoldBg,
                                ColorManager.scaffoldBg,
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    170.hBox,
                    const PlaceView(gamesWorldEntryPlace),
                    SizedBox(
                      height: 410.h,
                      child: Stack(
                        children: [
                          Container(
                            height: 375.h,
                            padding: context.paddingOnly(
                                top: 10, start: 10, end: 10, bottom: 1),
                            margin: context.paddingSymmetric(horizontal: 20),
                            decoration: BoxDecoration(
                              color: ColorManager.surfaceCardColor,
                              borderRadius: 15.radius,
                              boxShadow: [
                                BoxShadow(
                                  color: AppRole.shadow(0.25),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2.5),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                TextWidget(
                                  GamesStrings.recommendedGames.tr(),
                                  padding:
                                      context.paddingSymmetric(horizontal: 10),
                                  style: context.bodyMedium.bold.size(15),
                                ),
                                8.hBox,
                                SizedBox(
                                  height: 330.h,
                                  child: AppAsyncView(
                                    reqState:
                                        widget.bloc.state.reqStateCatalogue,
                                    title: GamesStrings.noGames.tr(),
                                    subTitle: GamesStrings.noGamesMsg.tr(),
                                    isBlock: GamesStrings.loadFailed.tr(),
                                    onTap: () {
                                      widget.bloc.add(
                                        const FetchGamesEvent(
                                            isGamesLoading: false),
                                      );
                                      if (widget.bloc.state.reqStateGamers.isError) {
                                        widget.bloc.add(const FetchGamersEvent());
                                      }
                                    },
                                    child: NotificationListener<
                                        ScrollNotification>(
                                      onNotification:
                                          (ScrollNotification notification) {
                                        if (notification
                                            is OverscrollNotification) {
                                          if ((notification
                                                      .dragDetails?.delta.dy ??
                                                  0) <
                                              0) {
                                            di<ExploreBloc>().add(
                                              const ScrollGameEvent(
                                                isScrolled: true,
                                              ),
                                            );
                                          }
                                          if ((notification
                                                      .dragDetails?.delta.dy ??
                                                  0) >
                                              0) {
                                            di<ExploreBloc>().add(
                                              const ScrollGameEvent(
                                                isScrolled: false,
                                              ),
                                            );
                                          }
                                        }
                                        return true;
                                      },
                                      child: GamesGridWidget(
                                        bloc: widget.bloc,
                                        shrinkWrap: true,
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        maxItems:
                                            widget.bloc.state.isScrolled == true
                                                ? null
                                                : 9,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    10.hBox,
                    TextWidget(
                      GamesStrings.activeGamer.tr(),
                      padding: context.paddingSymmetric(horizontal: 15),
                      style: context.bodyMedium.bold.size(15),
                    ),
                    5.hBox,
                    AutoScrollGamers(bloc: widget.bloc),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AutoScrollGamers extends StatefulWidget {
  final ExploreBloc bloc;

  const AutoScrollGamers({super.key, required this.bloc});

  @override
  State<AutoScrollGamers> createState() => _AutoScrollGamersState();
}

class _AutoScrollGamersState extends State<AutoScrollGamers> {
  final ScrollController _scrollController = ScrollController();
  late double itemWidth;
  late Timer _autoScrollTimer;
  bool _isAnimating = false;

  int currentIndex = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    itemWidth = 65.w + (8.w * 2);
  }

  @override
  void initState() {
    super.initState();
    _autoScrollTimer = Timer.periodic(const Duration(seconds: 3), (timer) {
      if (!mounted) return;
      if (!_isAnimating) _scrollToNextItem();
    });
  }

  @override
  void dispose() {
    _autoScrollTimer.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _scrollToNextItem() async {
    final gamers = widget.bloc.state.gamers;
    if (gamers.isEmpty || !_scrollController.hasClients) return;

    final nextIndex = currentIndex + 1;
    if (nextIndex >= gamers.length) {
      _autoScrollTimer.cancel();
      return;
    }

    final double targetOffset = nextIndex * itemWidth;

    // Avoids overlapping animate calls.
    _isAnimating = true;
    try {
      await _scrollController.animateTo(
        targetOffset.clamp(
          _scrollController.position.minScrollExtent,
          _scrollController.position.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOut,
      );
    } catch (e) {
      // animateTo can throw when the controller is disposed while animating.
    } finally {
      _isAnimating = false;
    }

    currentIndex = nextIndex;

    // Loads the next page near the end of the list.
    if (nextIndex >= gamers.length - 2) {
      widget.bloc.add(const FetchMoreGamersEvent());
    }
  }

  @override
  Widget build(BuildContext context) {
    // Both calls failed: the games card above already shows the error and the retry.
    if (widget.bloc.state.reqStateGamers.isError && widget.bloc.state.reqStateCatalogue.isError) {
      return const SizedBox.shrink();
    }
    return AppAsyncView(
      reqState: widget.bloc.state.reqStateGamers,
      title: '',
      subTitle: '',
      onTap: () => widget.bloc.add(const FetchGamersEvent()),
      child: SizedBox(
        height: 90.h,
        width: ScreenUtil().screenWidth,
        child: ListView.builder(
          controller: _scrollController,
          scrollDirection: Axis.horizontal,
          // Non-snapping physics, so a drag does not fight animateTo.
          physics: const BouncingScrollPhysics(),
          itemCount: widget.bloc.state.gamers.length,
          itemExtent: itemWidth,
          itemBuilder: (context, index) {
            final gamer = widget.bloc.state.gamers[index];
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: AppSpace.sm.w),
              child: GestureDetector(
                onTap: () {
                  Methods().userProfileNavigator(
                    context: context,
                    userId: gamer.id.toString(),
                  );
                },
                child: UserImage(
                  image: gamer.profile?.image ?? '',
                  displayName: gamer.name ?? '',
                  imageSize: 65.w,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The top bar of the games page: the header every page draws, with the back arrow, the player's picture, the coins
/// and the ranking entry.
class GamesTopBar extends StatelessWidget implements PreferredSizeWidget {
  const GamesTopBar({super.key});

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final ink = PageHeaderPaint.of(ColorManager.palette.isDark ? Brightness.dark : Brightness.light)?.ink ?? AppRole.onBar;
    return AppTopBar(
      titleSpacing: 0,
      titleWidget: Row(
        children: [
          ImageViewWidget(
            url: MyDataModel.getInstance().profile?.image ?? '',
            displayName: MyDataModel.getInstance().name ?? '',
            height: 40.h,
            width: 40.w,
            shape: BoxShape.circle,
            border: Border.all(color: ink),
          ),
          5.wBox,
          Stack(
            alignment: AlignmentDirectional.centerStart,
            children: [
              Container(
                height: 20.h,
                padding: context.paddingSymmetric(vertical: 3, horizontal: 5).copyWith(start: 22),
                decoration: BoxDecoration(color: AppRole.shadow(0.4), borderRadius: 15.radius),
                child: ValueListenableBuilder<String?>(
                  valueListenable: PlaceValue.listenable<String>('wallet.balance', 'coins'),
                  builder: (_, coins, __) => TextWidget(coins ?? '0', style: context.bodySmall.bold.colorExt(AppRole.amber)),
                ),
              ),
              PlaceWidget('wallet.coin_icon', args: {'height': 22.h, 'width': 22.w, 'fallbackAsset': GamesAssets.coinPayment}),
            ],
          ),
        ],
      ),
      actions: [
        if (rankingEntryVisible)
          IconButton(
            onPressed: () => PlaceActions.fire('ranking.open', {'context': context, 'tab': 3}),
            icon: Image.asset(GamesAssets.reward, height: 30.h, width: 30.w),
          ),
      ],
    );
  }
}

/// The page's [AppScaffold] already paints the header band; the body paints the default one only when there is no
/// band.
class _OneHeader extends StatelessWidget {
  const _OneHeader({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => BackgroundImgWidget.hasChosenHeaderBand ? child : BackgroundImgWidget(headerMode: HeaderMode.main, child: child);
}
