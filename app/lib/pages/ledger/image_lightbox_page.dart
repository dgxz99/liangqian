import 'dart:io';

import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/frosted_widgets.dart';

/// 账单图片三层展示 · 第三层：原比例全屏缩放灯箱（支持多图左右滑动与双指缩放）。
///
/// 顶部操作条采用 `FrostedChromeContainer`（静态单处模糊，严格遵守性能护栏）。
class ImageLightboxPage extends StatefulWidget {
  const ImageLightboxPage({
    super.key,
    required this.files,
    this.initialIndex = 0,
  });

  final List<File> files;
  final int initialIndex;

  @override
  State<ImageLightboxPage> createState() => _ImageLightboxPageState();
}

class _ImageLightboxPageState extends State<ImageLightboxPage> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(
      0,
      widget.files.isEmpty ? 0 : widget.files.length - 1,
    );
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.paddingOf(context).top;
    final screenPxWidth =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context) *
                1.5)
            .round()
            .clamp(1080, 2048);

    return Scaffold(
      backgroundColor: const Color(0xFF06080D),
      body: Stack(
        children: [
          // 主画布：左右滑动切换 + 原比例双指缩放
          PageView.builder(
            controller: _pageController,
            itemCount: widget.files.length,
            onPageChanged: (i) => setState(() => _currentIndex = i),
            itemBuilder: (ctx, index) {
              return InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(
                  child: Image.file(
                    widget.files[index],
                    fit: BoxFit.contain,
                    cacheWidth: screenPxWidth,
                    errorBuilder: (_, _, _) => const Icon(
                      FLucideIcons.imageOff,
                      size: 48,
                      color: Colors.white54,
                    ),
                  ),
                ),
              );
            },
          ),

          // 顶部悬浮毛玻璃操作条（关闭按钮 + 页码指示）
          Positioned(
            top: topInset + 12,
            left: 16,
            right: 16,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: FrostedChromeContainer(
                    borderRadius: BorderRadius.circular(999),
                    blurSigma: 20,
                    padding: const EdgeInsets.all(10),
                    child: const Icon(
                      FLucideIcons.x,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
                if (widget.files.length > 1)
                  FrostedChromeContainer(
                    borderRadius: BorderRadius.circular(999),
                    blurSigma: 20,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    child: TabularText(
                      '${_currentIndex + 1} / ${widget.files.length}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
