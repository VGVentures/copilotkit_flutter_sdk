import 'package:a2ui_core/a2ui_core.dart';
import 'package:a2ui_flutter/a2ui_flutter.dart';
import 'package:example/a2ui/item_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A v0.9 surface of the example's [ItemCatalog], rendered from
/// [components] and [data] as the agent would send them.
class ItemSurface({
  required final List<Map<String, Object?>> components,
  final Map<String, Object?>? data,
}) {
  /// The surface's id.
  static const surfaceId = 'items';

  late final MessageProcessor<ComponentImplementation> _processor;

  /// The actions the surface emitted, in order.
  final List<A2uiRendererAction> actions = [];

  /// Applies the surface's messages and pumps it.
  Future<void> pump(WidgetTester tester) async {
    _processor = MessageProcessor<ComponentImplementation>(
      catalogs: [const ItemCatalog().catalog],
    );
    addTearDown(_processor.dispose);
    _processor.model.onAction.subscribe(actions.add);
    _processor.processMessages([
      {
        'version': 'v0.9',
        'createSurface': {'surfaceId': surfaceId, 'catalogId': ItemCatalog.id},
      },
      {
        'version': 'v0.9',
        'updateComponents': {'surfaceId': surfaceId, 'components': components},
      },
      if (data != null)
        {
          'version': 'v0.9',
          'updateDataModel': {
            'surfaceId': surfaceId,
            'path': '/',
            'value': data,
          },
        },
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: A2uiSurface(surface: surface)),
        ),
      ),
    );
  }

  /// The rendered surface.
  SurfaceModel<ComponentImplementation> get surface =>
      _processor.model.getSurface(surfaceId)!;

  /// The value at [path] of the surface's data.
  Object? read(String path) => surface.dataModel.get(path);
}
