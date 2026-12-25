import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'models.dart';

const forest = Color(0xff214d40),
    paper = Color(0xfff7f5ef),
    ink = Color(0xff243d35),
    muted = Color(0xff748078),
    line = Color(0xffe5e8e0);
const mint = Color(0xffe0efe6);
const positive = Color(0xff3e856a);
Color fg(BuildContext c) => Theme.of(c).colorScheme.onSurface;
Color mutedColor(BuildContext c) => Theme.of(c).colorScheme.onSurfaceVariant;
Color surface(BuildContext c) => Theme.of(c).colorScheme.surface;
Color border(BuildContext c) => Theme.of(c).colorScheme.outlineVariant;
Color accent(BuildContext c) => Theme.of(c).brightness == Brightness.dark
    ? const Color(0xff9bc8ae)
    : forest;
ThemeData ledgerTheme(bool dark) {
  final cs = dark
      ? const ColorScheme.dark(
          primary: Color(0xffa1cdb5),
          onPrimary: Color(0xff173b30),
          surface: Color(0xff21302a),
          onSurface: Color(0xffe7eee7),
          onSurfaceVariant: Color(0xffadbdb1),
          outlineVariant: Color(0xff405147),
          secondaryContainer: Color(0xff3c594b),
          onSecondaryContainer: Color(0xffd9f0df),
          error: Color(0xffffa99a),
        )
      : const ColorScheme.light(
          primary: forest,
          onPrimary: Colors.white,
          surface: Color(0xfffffefb),
          onSurface: ink,
          onSurfaceVariant: muted,
          outlineVariant: line,
          secondaryContainer: mint,
          onSecondaryContainer: forest,
          error: Color(0xffab5144),
        );
  return ThemeData(
    useMaterial3: true,
    fontFamily: "Roboto",
    colorScheme: cs,
    scaffoldBackgroundColor: dark ? const Color(0xff17231e) : paper,
    dividerColor: cs.outlineVariant,
    textTheme: TextTheme(
      titleLarge: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: cs.onSurface,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: cs.onSurface,
      ),
      bodyMedium: TextStyle(fontSize: 14, color: cs.onSurface),
      bodySmall: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: cs.surface,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cs.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: cs.outlineVariant),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xff17231e) : paper,
      foregroundColor: cs.onSurface,
      elevation: 0,
      centerTitle: true,
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: cs.outlineVariant),
        foregroundColor: cs.onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: forest,
        side: BorderSide.none,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
        minimumSize: const Size(48, 48),
      ),
    ),
  );
}

IconData iconFor(String name) => switch (name) {
  'restaurant' => Icons.restaurant_rounded,
  'bus' => Icons.directions_bus_outlined,
  'shopping' => Icons.shopping_bag_outlined,
  'book' => Icons.menu_book_rounded,
  'game' => Icons.sports_esports_outlined,
  'home' => Icons.home_outlined,
  'health' => Icons.favorite_border_rounded,
  'income' => Icons.south_rounded,
  'gift' => Icons.card_giftcard_rounded,
  'bank' => Icons.account_balance_outlined,
  'wallet' => Icons.account_balance_wallet_outlined,
  'wechat' => Icons.chat_bubble_outline_rounded,
  'cash' => Icons.payments_outlined,
  'credit' => Icons.credit_card_outlined,
  'transfer' => Icons.swap_horiz_rounded,
  _ => Icons.more_horiz_rounded,
};
(Color, Color) colorFor(String name) => switch (name) {
  'restaurant' => (const Color(0xfff5e5da), const Color(0xffa76a53)),
  'bus' || 'wallet' => (const Color(0xffe4edf2), const Color(0xff5f8ca8)),
  'shopping' || 'cash' => (const Color(0xfff2e9d8), const Color(0xffad8250)),
  'book' ||
  'income' ||
  'bank' ||
  'gift' ||
  'wechat' => (const Color(0xffe0ede5), const Color(0xff4e866c)),
  'game' => (const Color(0xffeae7f4), const Color(0xff8175a6)),
  'home' => (const Color(0xffeee6d7), const Color(0xff9d8059)),
  'health' => (const Color(0xfff5e4e7), const Color(0xffb16d77)),
  _ => (const Color(0xffe9ebe5), const Color(0xff6f7e72)),
};

class TypeIcon extends StatelessWidget {
  final String name;
  final double size;
  final bool selected;
  const TypeIcon(this.name, {super.key, this.size = 43, this.selected = false});
  @override
  Widget build(BuildContext context) {
    final c = colorFor(name);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: c.$1,
        borderRadius: BorderRadius.circular(14),
        border: selected ? Border.all(color: forest, width: 2) : null,
      ),
      child: Icon(iconFor(name), color: c.$2, size: size * .52),
    );
  }
}

class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 20,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: surface(context),
      border: Border.all(color: border(context)),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}

class SmallLabel extends StatelessWidget {
  final String text;
  const SmallLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(color: mutedColor(context), fontSize: 12));
}

class IconBox extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String tooltip;
  const IconBox(this.icon, {super.key, this.onTap, this.tooltip = ''});
  @override
  Widget build(BuildContext c) => Tooltip(
    message: tooltip,
    child: Material(
      color: surface(c),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border(c)),
          ),
          child: Icon(icon, size: 22, color: fg(c)),
        ),
      ),
    ),
  );
}

class PageHeader extends StatelessWidget {
  final String title, subtitle;
  final List<Widget> actions;
  const PageHeader(
    this.title,
    this.subtitle, {
    super.key,
    this.actions = const [],
  });
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 13),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SmallLabel(subtitle),
              const SizedBox(height: 3),
              Text(
                title,
                style: TextStyle(
                  fontSize: 31,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.3,
                  color: fg(c),
                ),
              ),
            ],
          ),
        ),
        ...actions,
      ],
    ),
  );
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  const SectionTitle(this.title, {super.key, this.subtitle, this.trailing});
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: fg(c),
                ),
              ),
              if (subtitle != null) SmallLabel(subtitle!),
            ],
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class HeroCard extends StatelessWidget {
  final String label, badge, label1, label2;
  final int cents, cents1, cents2;
  const HeroCard({
    super.key,
    required this.label,
    required this.badge,
    required this.cents,
    required this.label1,
    required this.cents1,
    required this.label2,
    required this.cents2,
  });
  @override
  Widget build(BuildContext c) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      color: forest,
      boxShadow: [
        BoxShadow(
          color: forest.withValues(alpha: .13),
          blurRadius: 16,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        Positioned(
          right: -70,
          top: -105,
          child: Container(
            width: 280,
            height: 280,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white12),
              boxShadow: [
                BoxShadow(
                  color: Colors.white.withValues(alpha: .025),
                  spreadRadius: 18,
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: .015),
                  spreadRadius: 40,
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 17, 22, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        color: Color(0xffdce9e0),
                        fontSize: 13,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .10),
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(color: Colors.white, fontSize: 11),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  '¥${money(cents)}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: Colors.white24),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(child: _metric(label1, cents1)),
                  Container(height: 40, width: 1, color: Colors.white24),
                  const SizedBox(width: 18),
                  Expanded(child: _metric(label2, cents2)),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
  Widget _metric(String s, int n) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(s, style: const TextStyle(color: Color(0xffc9dbd0), fontSize: 11.5)),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          '¥${money(n)}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}

class SegmentBar extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  const SegmentBar(this.labels, this.index, this.onChanged, {super.key});
  @override
  Widget build(BuildContext c) => Container(
    height: 43,
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Theme.of(c).colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        for (final item in labels.indexed)
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onChanged(item.$1),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: index == item.$1 ? surface(c) : Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  item.$2,
                  style: TextStyle(
                    fontWeight: index == item.$1
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: index == item.$1 ? fg(c) : mutedColor(c),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

void toast(BuildContext c, String msg) {
  ScaffoldMessenger.of(c).showSnackBar(
    SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
  );
}

Future<T?> choose<T>(
  BuildContext c,
  String title,
  List<T> options,
  String Function(T) label,
) {
  return showModalBottomSheet<T>(
    context: c,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(title, style: Theme.of(ctx).textTheme.titleLarge),
          ),
          for (final x in options)
            ListTile(title: Text(label(x)), onTap: () => Navigator.pop(ctx, x)),
        ],
      ),
    ),
  );
}

Future<bool> confirm(
  BuildContext c,
  String title,
  String body, {
  String action = '确定',
}) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
Future<String?> inputText(
  BuildContext c,
  String title, {
  String initial = '',
  String hint = '',
  bool obscure = false,
  TextInputType? keyboard,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: obscure,
        keyboardType: keyboard,
        decoration: InputDecoration(hintText: hint),
        onSubmitted: (s) => Navigator.pop(ctx, s),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text),
          child: const Text('确定'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}
