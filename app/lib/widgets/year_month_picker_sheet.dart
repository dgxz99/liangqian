import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import 'frosted_widgets.dart';

/// 弹出基于 `forui` [FPicker] 的双列滚轮年月选择器（年份 + 月份）。
///
/// 丝滑流畅、无多余网格方块嵌套，支持一键跳回本月。
/// 返回选中的 `YYYY-MM` 字符串；用户取消返回 `null`。
Future<String?> showYearMonthPickerSheet({
  required BuildContext context,
  required String initialMonthKey,
  DateTime? now,
}) {
  return showFrostedBottomSheet<String>(
    context: context,
    builder: (_) => _YearMonthWheelSheetBody(
      initialMonthKey: initialMonthKey,
      now: now ?? DateTime.now(),
    ),
  );
}

class _YearMonthWheelSheetBody extends StatefulWidget {
  const _YearMonthWheelSheetBody({
    required this.initialMonthKey,
    required this.now,
  });

  final String initialMonthKey;
  final DateTime now;

  @override
  State<_YearMonthWheelSheetBody> createState() =>
      _YearMonthWheelSheetBodyState();
}

class _YearMonthWheelSheetBodyState extends State<_YearMonthWheelSheetBody> {
  static const int _minYear = 2000;
  static const int _maxYear = 2040;

  late final List<int> _years;
  late final FPickerController _controller;

  @override
  void initState() {
    super.initState();
    _years = [for (var y = _minYear; y <= _maxYear; y++) y];
    final parsed = DateTimeBoundary.parseMonthKey(widget.initialMonthKey);
    final yearIndex = (parsed.year - _minYear).clamp(0, _years.length - 1);
    final monthIndex = (parsed.month - 1).clamp(0, 11);
    _controller = FPickerController(indexes: [yearIndex, monthIndex]);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 确认当前滚轮选中的年月并返回 `YYYY-MM`。
  void _confirmSelection() {
    final indexes = _controller.value;
    final year = _years[indexes[0].clamp(0, _years.length - 1)];
    final month = (indexes[1].clamp(0, 11)) + 1;
    Navigator.of(context).pop(DateTimeBoundary.formatMonthKey(year, month));
  }

  /// 滚轮平滑回到当前系统自然月。
  Future<void> _jumpToCurrentMonth() async {
    final yearIdx = (widget.now.year - _minYear).clamp(0, _years.length - 1);
    final monthIdx = (widget.now.month - 1).clamp(0, 11);
    await _controller.animateTo([yearIdx, monthIdx]);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 极简工具头：纯灰无框取消 | 本月快捷 | 主题色加粗确定
          Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).pop(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Text(
                    '取消',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: tokens.textTertiary,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: _jumpToCurrentMonth,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    '回到本月',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textSecondary,
                    ),
                  ),
                ),
              ),
              const Spacer(),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _confirmSelection,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  child: Text(
                    '确定',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: tokens.accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // 双列滚轮（年份 + 月份），单层干净无外框嵌套
          SizedBox(
            height: 210,
            child: FPicker(
              control: .managed(controller: _controller),
              children: [
                FPickerWheel(
                  flex: 3,
                  children: _years
                      .map(
                        (y) => TabularText(
                          '$y年',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: tokens.textPrimary,
                          ),
                        ),
                      )
                      .toList(),
                ),
                FPickerWheel(
                  flex: 2,
                  loop: true,
                  children: [
                    for (var m = 1; m <= 12; m++)
                      TabularText(
                        '$m月',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: tokens.textPrimary,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
