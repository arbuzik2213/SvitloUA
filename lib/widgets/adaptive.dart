import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

/// Розміри екрана, від яких змінюється розкладка.
///
/// iPhone Duo: зовнішній екран 466×678 pt — звичайний телефон; внутрішній
/// 669×951 pt (розкритий горизонтально — 951×669) — як невеликий iPad.
/// iPad: 744…1032 pt завширшки в портреті, 1133…1376 у ландшафті.
class Breakpoints {
  /// Коротша сторона від цієї — уже не телефон (внутрішній екран Duo, iPad).
  static const tablet = 600.0;

  /// Ширина, з якої головний екран показує дві панелі: список і графік.
  static const twoPane = 840.0;

  /// Найбільша ширина колонки з текстом і циферблатом.
  static const column = 680.0;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).shortestSide >= tablet;
}

/// Застосунок зроблено під вузький екран: на широкому показуємо колонку
/// посередині, а фон теми — на весь екран.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    if (size.shortestSide < Breakpoints.tablet ||
        size.width <= Breakpoints.column) {
      return child;
    }
    return ColoredBox(
      color: context.palette.paper,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Breakpoints.column),
          child: child,
        ),
      ),
    );
  }
}

/// Переходи між екранами як на iPhone, але кожен відкритий екран (крім
/// головного — він сам розкладається на дві панелі) — колонкою посередині.
class ReadablePageTransitionsBuilder extends PageTransitionsBuilder {
  const ReadablePageTransitionsBuilder();

  static const _inner = CupertinoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      _inner.buildTransitions(route, context, animation, secondaryAnimation,
          route.isFirst ? child : ReadableWidth(child: child));
}

/// Де розділити екран на дві панелі. Якщо система повідомляє про згин чи
/// шарнір (iPhone Duo розкритий, складні Android), ділимо точно по ньому,
/// щоб жоден текст не потрапив на згин; інакше — ліва панель ~40%.
({double left, double gap}) twoPaneSplit(MediaQueryData mq) {
  final w = mq.size.width;
  for (final f in mq.displayFeatures) {
    final b = f.bounds;
    final vertical = b.height >= mq.size.height * 0.8;
    if (vertical && b.left > w * 0.25 && b.right < w * 0.75) {
      return (left: b.left, gap: b.width);
    }
  }
  // Система згин не повідомила. Ширина 840…1000 буває лише в розкритого
  // складаного телефона (iPad навіть mini — від 1133), а згин у нього
  // посередині, тож ділимо навпіл із запасом 40 pt.
  if (w < 1000) return (left: (w - 40) / 2, gap: 40);
  return (left: (w * 0.4).clamp(340.0, 460.0), gap: 0);
}
