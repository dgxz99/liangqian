import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:forui/forui.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'frosted_widgets.dart';

/// 弹出唯一 1 层真毛玻璃「一体化日期与时间选择抽屉」（1:1 对齐 `docs/DESIGN.md` v9 第 22/23 屏）：
/// - 彻底弃用 Android Material 12 小时制圆形时钟弹窗，零嵌套抽屉；
/// - 主视图（月历）：纯灰无框「取消」|「选择时间」|主题色「确定」、快捷三胶囊（今天/昨天/前天）、
///   可点年月胶囊 `YYYY年M月 ⌄` + 左右翻月、7 列等宽数字月历、底部 `时刻（24小时制）` 入口；
/// - 原地切页 1（年月快选）：`< 返回月历` + 双列年月毛玻璃滚轮（`CupertinoPicker`）；
/// - 原地切页 2（24h 时刻）：`< 返回月历` + `00~23 时 | 00~59 分` 双列毛玻璃滚轮（无上午/下午）。
Future<DateTime?> showDateTimePickerSheet({
  required BuildContext context,
  required DateTime initialDateTime,
  DateTime? now,
  bool showTimeRow = true,
  String title = '选择时间',
}) {
  return showFrostedBottomSheet<DateTime>(
    context: context,
    builder: (_) => _UnifiedDateTimeSheetBody(
      initialDateTime: initialDateTime,
      now: now ?? DateTime.now(),
      showTimeRow: showTimeRow,
      title: title,
    ),
  );
}

enum _DateTimeSheetStep { calendar, yearMonth, timeWheel }

class _UnifiedDateTimeSheetBody extends StatefulWidget {
  const _UnifiedDateTimeSheetBody({
    required this.initialDateTime,
    required this.now,
    required this.showTimeRow,
    required this.title,
  });

  final DateTime initialDateTime;
  final DateTime now;
  final bool showTimeRow;
  final String title;

  @override
  State<_UnifiedDateTimeSheetBody> createState() =>
      _UnifiedDateTimeSheetBodyState();
}

class _UnifiedDateTimeSheetBodyState extends State<_UnifiedDateTimeSheetBody> {
  static const int _minYear = 2000;
  static const int _maxYear = 2040;
  static const List<String> _weekdays = ['一', '二', '三', '四', '五', '六', '日'];

  late _DateTimeSheetStep _step;
  late DateTime _selectedDate;
  late DateTime _displayedMonth;
  late int _hour;
  late int _minute;

  // 年月快选滚轮临时草稿状态
  late int _draftYear;
  late int _draftMonth;
  FixedExtentScrollController? _yearCtrl;
  FixedExtentScrollController? _monthCtrl;

  // 24h 时刻滚轮控制器
  FixedExtentScrollController? _hourCtrl;
  FixedExtentScrollController? _minuteCtrl;
  final List<FixedExtentScrollController> _retiredControllers = [];

  DateTime get _todayDate =>
      DateTime(widget.now.year, widget.now.month, widget.now.day);

  /// 使用日历天减法计算昨天/前天，规避春季夏令时（23 小时日）导致的偏移 Bug。
  DateTime get _yesterdayDate =>
      DateTime(widget.now.year, widget.now.month, widget.now.day - 1);

  DateTime get _dayBeforeDate =>
      DateTime(widget.now.year, widget.now.month, widget.now.day - 2);

  DateTime get _combined => DateTime(
    _selectedDate.year,
    _selectedDate.month,
    _selectedDate.day,
    _hour,
    _minute,
  );

  String get _timeLabel =>
      '${_hour.toString().padLeft(2, '0')}:${_minute.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    _step = _DateTimeSheetStep.calendar;
    _selectedDate = DateTime(
      widget.initialDateTime.year,
      widget.initialDateTime.month,
      widget.initialDateTime.day,
    );
    _displayedMonth = DateTime(_selectedDate.year, _selectedDate.month);
    _hour = widget.initialDateTime.hour;
    _minute = widget.initialDateTime.minute;
    _draftYear = _displayedMonth.year.clamp(_minYear, _maxYear);
    _draftMonth = _displayedMonth.month;
  }

  void _retireController(FixedExtentScrollController? ctrl) {
    if (ctrl != null) _retiredControllers.add(ctrl);
  }

  @override
  void dispose() {
    _yearCtrl?.dispose();
    _monthCtrl?.dispose();
    _hourCtrl?.dispose();
    _minuteCtrl?.dispose();
    for (final c in _retiredControllers) {
      c.dispose();
    }
    super.dispose();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  void _selectDate(DateTime date) {
    setState(() {
      _selectedDate = DateTime(date.year, date.month, date.day);
      _displayedMonth = DateTime(date.year, date.month);
    });
  }

  void _shiftDisplayedMonth(int delta) {
    final next = DateTime(_displayedMonth.year, _displayedMonth.month + delta);
    if (next.year < _minYear || next.year > _maxYear) return;
    setState(() => _displayedMonth = next);
  }

  void _openYearMonthView() {
    _retireController(_yearCtrl);
    _retireController(_monthCtrl);
    _draftYear = _displayedMonth.year.clamp(_minYear, _maxYear);
    _draftMonth = _displayedMonth.month;
    _yearCtrl = FixedExtentScrollController(initialItem: _draftYear - _minYear);
    _monthCtrl = FixedExtentScrollController(initialItem: _draftMonth - 1);
    setState(() => _step = _DateTimeSheetStep.yearMonth);
  }

  void _applyYearMonthAndReturn() {
    final maxDay = DateUtils.getDaysInMonth(_draftYear, _draftMonth);
    final clampedDay = _selectedDate.day.clamp(1, maxDay);
    setState(() {
      _displayedMonth = DateTime(_draftYear, _draftMonth);
      _selectedDate = DateTime(_draftYear, _draftMonth, clampedDay);
      _step = _DateTimeSheetStep.calendar;
    });
  }

  void _openTimeWheelView() {
    _retireController(_hourCtrl);
    _retireController(_minuteCtrl);
    _hourCtrl = FixedExtentScrollController(initialItem: _hour);
    _minuteCtrl = FixedExtentScrollController(initialItem: _minute);
    setState(() => _step = _DateTimeSheetStep.timeWheel);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: switch (_step) {
          _DateTimeSheetStep.calendar => _buildCalendarView(context),
          _DateTimeSheetStep.yearMonth => _buildYearMonthView(context),
          _DateTimeSheetStep.timeWheel => _buildTimeWheelView(context),
        },
      ),
    );
  }

  /// 视图 A（第 22 屏）：月历主视图（对称顶栏 + 快捷三胶囊 + 年月快选 + 7 列月历 + 24h 时刻入口）。
  Widget _buildCalendarView(BuildContext context) {
    final tokens = context.lqTokens;
    final daysInMonth = DateUtils.getDaysInMonth(
      _displayedMonth.year,
      _displayedMonth.month,
    );
    // 周一 = 1 -> 偏移 0；周日 = 7 -> 偏移 6
    final firstWeekdayOffset =
        DateTime(_displayedMonth.year, _displayedMonth.month, 1).weekday - 1;
    final totalSlots = ((firstWeekdayOffset + daysInMonth + 6) ~/ 7) * 7;

    return Padding(
      key: const ValueKey('dt_calendar'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. 对称极简顶栏：纯灰文字取消（无白底方块）| 选择时间 | 主题色加粗确定
          _SymmetricSheetHeader(
            leading: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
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
            title: widget.title,
            trailing: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(_combined),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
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
          ),
          const SizedBox(height: 14),

          // 2. 快捷日期三胶囊：今天 | 昨天 | 前天
          Row(
            children: [
              Expanded(
                child: _QuickDatePill(
                  label: '今天',
                  selected: _isSameDay(_selectedDate, _todayDate),
                  onTap: () => _selectDate(_todayDate),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickDatePill(
                  label: '昨天',
                  selected: _isSameDay(_selectedDate, _yesterdayDate),
                  onTap: () => _selectDate(_yesterdayDate),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickDatePill(
                  label: '前天',
                  selected: _isSameDay(_selectedDate, _dayBeforeDate),
                  onTap: () => _selectDate(_dayBeforeDate),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 3. 月历导航栏：左可点年月胶囊 `YYYY年M月 ⌄` + 右双圆翻月钮
          Row(
            children: [
              GestureDetector(
                onTap: _openYearMonthView,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: tokens.isDark
                          ? const [Color(0x88242E3D), Color(0x661B2330)]
                          : [
                              const Color(0xE8FFFFFF),
                              Color.lerp(
                                const Color(0xD9FFFFFF),
                                tokens.accent,
                                0.08,
                              )!,
                            ],
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: tokens.accent.withValues(
                        alpha: tokens.isDark ? 0.34 : 0.24,
                      ),
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TabularText(
                        '${_displayedMonth.year}年${_displayedMonth.month}月',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: tokens.textPrimary,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        FLucideIcons.chevronDown,
                        size: 14,
                        color: tokens.accent,
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              _CircleNavButton(
                semanticsLabel: '上一月',
                icon: FLucideIcons.chevronLeft,
                onTap: () => _shiftDisplayedMonth(-1),
              ),
              const SizedBox(width: 8),
              _CircleNavButton(
                semanticsLabel: '下一月',
                icon: FLucideIcons.chevronRight,
                onTap: () => _shiftDisplayedMonth(1),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4. 干净 7 列等宽数字月历轻玻璃卡
          Container(
            padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
            decoration: BoxDecoration(
              color: tokens.isDark
                  ? const Color(0x521C2432)
                  : const Color(0x85FFFFFF),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: tokens.isDark
                    ? const Color(0x1CFFFFFF)
                    : const Color(0xDBFFFFFF),
                width: 1,
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    for (final wd in _weekdays)
                      Expanded(
                        child: Center(
                          child: Text(
                            wd,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: tokens.textTertiary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: totalSlots,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 2,
                    mainAxisExtent: 38,
                  ),
                  itemBuilder: (ctx, index) {
                    final dayNum = index - firstWeekdayOffset + 1;
                    if (dayNum < 1 || dayNum > daysInMonth) {
                      return const SizedBox.shrink();
                    }
                    final cellDate = DateTime(
                      _displayedMonth.year,
                      _displayedMonth.month,
                      dayNum,
                    );
                    final isSelected = _isSameDay(cellDate, _selectedDate);
                    final isToday = _isSameDay(cellDate, _todayDate);

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _selectDate(cellDate),
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          width: 34,
                          height: 34,
                          decoration: isSelected
                              ? BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: tokens.orbGradientColors,
                                  ),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(
                                      alpha: tokens.isDark ? 0.24 : 0.56,
                                    ),
                                    width: 1,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: tokens.accent.withValues(
                                        alpha: 0.36,
                                      ),
                                      blurRadius: 10,
                                      offset: const Offset(0, 4),
                                    ),
                                  ],
                                )
                              : isToday
                              ? BoxDecoration(
                                  color: tokens.accentSoft,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tokens.accent.withValues(
                                      alpha: 0.35,
                                    ),
                                    width: 1,
                                  ),
                                )
                              : null,
                          alignment: Alignment.center,
                          child: TabularText(
                            '$dayNum',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: isSelected || isToday
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: isSelected
                                  ? tokens.orbIconColor
                                  : (isToday
                                        ? tokens.accent
                                        : tokens.textPrimary),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          // 5. 底部「时刻（24小时制）」入口行（仅在时间模式下展示；日期区间模式隐藏）
          if (widget.showTimeRow) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.only(top: 13),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(color: tokens.divider, width: 0.7),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '时刻（24小时制）',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: tokens.textSecondary,
                    ),
                  ),
                  GestureDetector(
                    onTap: _openTimeWheelView,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(13, 7, 10, 7),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: tokens.isDark
                              ? [
                                  tokens.accent.withValues(alpha: 0.20),
                                  tokens.accent.withValues(alpha: 0.10),
                                ]
                              : [
                                  Color.lerp(
                                    const Color(0xEBFFFFFF),
                                    tokens.accent,
                                    0.06,
                                  )!,
                                  Color.lerp(
                                    const Color(0xD9FFFFFF),
                                    tokens.accent,
                                    0.14,
                                  )!,
                                ],
                        ),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: tokens.accent.withValues(
                            alpha: tokens.isDark ? 0.36 : 0.30,
                          ),
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            FLucideIcons.clock,
                            size: 15,
                            color: tokens.accent,
                          ),
                          const SizedBox(width: 6),
                          TabularText(
                            _timeLabel,
                            style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w700,
                              color: tokens.accent,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            FLucideIcons.chevronRight,
                            size: 14,
                            color: tokens.accent.withValues(alpha: 0.8),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 视图 B：单抽屉原地切页 · 年月快选双列滚轮。
  Widget _buildYearMonthView(BuildContext context) {
    final tokens = context.lqTokens;
    final years = [for (var y = _minYear; y <= _maxYear; y++) y];

    return Padding(
      key: const ValueKey('dt_year_month'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SymmetricSheetHeader(
            leading: _BackToCalendarButton(
              onTap: () => setState(() => _step = _DateTimeSheetStep.calendar),
            ),
            title: '选择年月',
            trailing: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _applyYearMonthAndReturn,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(
                  '完成',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: tokens.accent,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          _GlassWheelStage(
            height: 216,
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: CupertinoPicker(
                    scrollController: _yearCtrl,
                    itemExtent: 44,
                    squeeze: 1.08,
                    useMagnifier: true,
                    magnification: 1.06,
                    selectionOverlay: const SizedBox.shrink(),
                    onSelectedItemChanged: (idx) {
                      setState(() => _draftYear = years[idx]);
                    },
                    children: [
                      for (final y in years)
                        Center(
                          child: TabularText(
                            '$y年',
                            style: TextStyle(
                              fontSize: y == _draftYear ? 19 : 16,
                              fontWeight: y == _draftYear
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: y == _draftYear
                                  ? tokens.accent
                                  : tokens.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: CupertinoPicker(
                    scrollController: _monthCtrl,
                    looping: true,
                    itemExtent: 44,
                    squeeze: 1.08,
                    useMagnifier: true,
                    magnification: 1.06,
                    selectionOverlay: const SizedBox.shrink(),
                    onSelectedItemChanged: (idx) {
                      setState(() => _draftMonth = (idx % 12) + 1);
                    },
                    children: [
                      for (var m = 1; m <= 12; m++)
                        Center(
                          child: TabularText(
                            '$m月',
                            style: TextStyle(
                              fontSize: m == _draftMonth ? 19 : 16,
                              fontWeight: m == _draftMonth
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: m == _draftMonth
                                  ? tokens.accent
                                  : tokens.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 视图 C（第 23 屏）：单抽屉原地切页 · 24 小时制双列时/分毛玻璃滚轮（零 Material 圆形表盘）。
  Widget _buildTimeWheelView(BuildContext context) {
    final tokens = context.lqTokens;
    final dateText =
        '${_selectedDate.year}年${_selectedDate.month}月${_selectedDate.day}日';

    return Padding(
      key: const ValueKey('dt_time_wheel'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. 顶栏：< 返回月历 | 选择时刻 | 确定
          _SymmetricSheetHeader(
            leading: _BackToCalendarButton(
              onTap: () => setState(() => _step = _DateTimeSheetStep.calendar),
            ),
            title: '选择时刻',
            trailing: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).pop(_combined),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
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
          ),
          const SizedBox(height: 16),

          // 2. 24 小时制双列毛玻璃滚轮（00~23 时 | : | 00~59 分）
          _GlassWheelStage(
            height: 220,
            showColonAnchor: true,
            child: Row(
              children: [
                Expanded(
                  child: CupertinoPicker(
                    scrollController: _hourCtrl,
                    looping: true,
                    itemExtent: 46,
                    squeeze: 1.08,
                    useMagnifier: true,
                    magnification: 1.06,
                    selectionOverlay: const SizedBox.shrink(),
                    onSelectedItemChanged: (idx) {
                      setState(() => _hour = idx % 24);
                    },
                    children: [
                      for (var h = 0; h < 24; h++)
                        Center(
                          child: TabularText(
                            '${h.toString().padLeft(2, '0')} 时',
                            style: TextStyle(
                              fontSize: h == _hour ? 20 : 16,
                              fontWeight: h == _hour
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: h == _hour
                                  ? tokens.accent
                                  : tokens.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoPicker(
                    scrollController: _minuteCtrl,
                    looping: true,
                    itemExtent: 46,
                    squeeze: 1.08,
                    useMagnifier: true,
                    magnification: 1.06,
                    selectionOverlay: const SizedBox.shrink(),
                    onSelectedItemChanged: (idx) {
                      setState(() => _minute = idx % 60);
                    },
                    children: [
                      for (var m = 0; m < 60; m++)
                        Center(
                          child: TabularText(
                            '${m.toString().padLeft(2, '0')} 分',
                            style: TextStyle(
                              fontSize: m == _minute ? 20 : 16,
                              fontWeight: m == _minute
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: m == _minute
                                  ? tokens.accent
                                  : tokens.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3. 底部已选日期 + 高亮选中态时刻胶囊
          Container(
            padding: const EdgeInsets.only(top: 13),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: tokens.divider, width: 0.7),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '已选日期',
                      style: TextStyle(
                        fontSize: 11,
                        color: tokens.textTertiary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    TabularText(
                      dateText,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tokens.textSecondary,
                      ),
                    ),
                  ],
                ),
                GestureDetector(
                  onTap: () =>
                      setState(() => _step = _DateTimeSheetStep.calendar),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 15,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: tokens.orbGradientColors,
                      ),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: tokens.isDark ? 0.22 : 0.56,
                        ),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: tokens.accent.withValues(alpha: 0.30),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          FLucideIcons.clock,
                          size: 15,
                          color: tokens.orbIconColor,
                        ),
                        const SizedBox(width: 6),
                        TabularText(
                          _timeLabel,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: tokens.orbIconColor,
                          ),
                        ),
                      ],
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

class _SymmetricSheetHeader extends StatelessWidget {
  const _SymmetricSheetHeader({
    required this.leading,
    required this.title,
    required this.trailing,
  });

  final Widget leading;
  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return SizedBox(
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(alignment: Alignment.centerLeft, child: leading),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: tokens.textPrimary,
            ),
          ),
          Align(alignment: Alignment.centerRight, child: trailing),
        ],
      ),
    );
  }
}

class _BackToCalendarButton extends StatelessWidget {
  const _BackToCalendarButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(FLucideIcons.chevronLeft, size: 17, color: tokens.accent),
            const SizedBox(width: 1),
            Text(
              '返回月历',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: tokens.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickDatePill extends StatelessWidget {
  const _QuickDatePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        height: 36,
        decoration: BoxDecoration(
          gradient: selected
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: tokens.isDark
                      ? [
                          tokens.accent.withValues(alpha: 0.22),
                          tokens.accent.withValues(alpha: 0.12),
                        ]
                      : [
                          Color.lerp(
                            const Color(0xE6FFFFFF),
                            tokens.accent,
                            0.14,
                          )!,
                          Color.lerp(
                            const Color(0xD4FFFFFF),
                            tokens.accent,
                            0.08,
                          )!,
                        ],
                )
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: tokens.isDark
                      ? const [Color(0x66242D3C), Color(0x4D1A212E)]
                      : const [Color(0xC7FFFFFF), Color(0x8AFFFFFF)],
                ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected
                ? tokens.accent.withValues(alpha: tokens.isDark ? 0.48 : 0.36)
                : (tokens.isDark
                      ? const Color(0x1EFFFFFF)
                      : const Color(0xE6FFFFFF)),
            width: 1,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? tokens.accent : tokens.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _CircleNavButton extends StatelessWidget {
  const _CircleNavButton({
    required this.semanticsLabel,
    required this.icon,
    required this.onTap,
  });

  final String semanticsLabel;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Semantics(
      label: semanticsLabel,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: tokens.isDark
                ? const Color(0x66242D3C)
                : const Color(0xC4FFFFFF),
            shape: BoxShape.circle,
            border: Border.all(
              color: tokens.isDark
                  ? const Color(0x1FFFFFFF)
                  : const Color(0xE6FFFFFF),
              width: 1,
            ),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 16, color: tokens.textSecondary),
        ),
      ),
    );
  }
}

/// 滚轮毛玻璃底座 + 居中主题液态透镜选中高亮带（对齐第 23 屏 `wheel-surface` + `wheel-lens-band`）。
class _GlassWheelStage extends StatelessWidget {
  const _GlassWheelStage({
    required this.height,
    required this.child,
    this.showColonAnchor = false,
  });

  final double height;
  final Widget child;
  final bool showColonAnchor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.lqTokens;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: tokens.isDark
            ? const Color(0x521B2330)
            : const Color(0x80FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: tokens.isDark
              ? const Color(0x1AFFFFFF)
              : const Color(0xD9FFFFFF),
          width: 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 居中通透液态玻璃选中高亮带
          IgnorePointer(
            child: Container(
              height: 46,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: tokens.dockLensGradientColors,
                ),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: tokens.accent.withValues(
                    alpha: tokens.isDark ? 0.34 : 0.22,
                  ),
                  width: 1,
                ),
              ),
            ),
          ),
          if (showColonAnchor)
            IgnorePointer(
              child: Text(
                ':',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: tokens.accent.withValues(alpha: 0.62),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: child,
          ),
        ],
      ),
    );
  }
}
