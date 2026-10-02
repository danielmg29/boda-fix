// The escape hatches, from smallest to largest (Book 1 Chapter 18, on a phone):
//
//   configured  - extra BLOCKS on a derived screen ("parts used" under a job)
//   divergent   - a whole screen of your own for one model and one view
//
// Features register here at start-up. The kernel asks; it never imports a feature.
import 'package:flutter/widgets.dart';

import '../contract/meta.dart';

typedef DetailBlock = Widget Function(BuildContext context, ModelMeta model, Map<String, Object?> row);
typedef ScreenBuilder = Widget Function(BuildContext context, String? id);

class Overrides {
  Overrides._();

  static final _detailBlocks = <String, List<DetailBlock>>{};
  static final _screens = <String, ScreenBuilder>{};

  /// Adds a block under the fields of a model's detail screen.
  static void detailBlock(String model, DetailBlock block) => (_detailBlocks[model] ??= []).add(block);

  /// Replaces a derived screen. `view` is "list", "detail" or "form".
  static void screen(String model, String view, ScreenBuilder builder) => _screens['$model/$view'] = builder;

  static List<DetailBlock> blocksFor(String model) => _detailBlocks[model] ?? const [];

  static ScreenBuilder? screenFor(String model, String view) => _screens['$model/$view'];
}
