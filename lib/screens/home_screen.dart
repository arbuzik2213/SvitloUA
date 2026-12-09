import 'package:flutter/material.dart';

import '../i18n.dart';
import '../places.dart';
import '../theme.dart';
import '../widgets/adaptive.dart';
import 'place_screen.dart';
import 'places_screen.dart';

/// Головний екран. Вузький (iPhone, складений iPhone Duo) — список графіків,
/// графік відкривається окремим екраном. Широкий (розкритий iPhone Duo,
/// iPad у ландшафті) — список ліворуч, обраний графік праворуч.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width < Breakpoints.twoPane) {
      return const ReadableWidth(child: PlacesScreen());
    }
    final p = context.palette;
    final split = twoPaneSplit(mq);
    return ListenableBuilder(
      listenable: PlaceStore.instance,
      builder: (context, _) {
        final places = PlaceStore.instance.places;
        var sel = _selected;
        if (sel == null || !places.any((x) => x.id == sel)) {
          sel = places.firstOrNull?.id;
        }
        return Scaffold(
          backgroundColor: p.paper,
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: split.left,
                child: MediaQuery.removePadding(
                  context: context,
                  removeRight: true,
                  child: PlacesScreen(
                    selectedId: sel,
                    onOpen: (place) => setState(() => _selected = place.id),
                  ),
                ),
              ),
              // Згин екрана або тонка лінія між панелями.
              split.gap > 0
                  ? SizedBox(width: split.gap)
                  : VerticalDivider(width: 1, color: p.line),
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeLeft: true,
                  child: sel == null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Text(
                              tr('Додайте адресу ліворуч — тут зʼявиться графік.'),
                              textAlign: TextAlign.center,
                              style: body(16, color: p.muted),
                            ),
                          ),
                        )
                      : PlaceScreen(
                          key: ValueKey(sel),
                          placeId: sel,
                          embedded: true,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
