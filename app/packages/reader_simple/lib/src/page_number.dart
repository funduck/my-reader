import 'package:material_ui/material_ui.dart';

import 'reader_style.dart';

/// Font size of the page number under the pages.
const double _pageNumberFontSize = 12;

/// Text style of the page number: the ambient style with the muted colour.
TextStyle _pageNumberStyle(BuildContext context, ReaderStyle style) {
  final ambient = DefaultTextStyle.of(context).style
      .merge(TextStyle(color: style.muted, fontSize: _pageNumberFontSize));
  return MediaQuery.boldTextOf(context)
      ? ambient.merge(const TextStyle(fontWeight: FontWeight.bold))
      : ambient;
}

/// Height of the line of the page number, as the [PageNumber] draws it.
///
/// The pages need it before they are laid out: the page is what is left of
/// the view after the number.
double pageNumberHeight(BuildContext context, ReaderStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: '0', style: _pageNumberStyle(context, style)),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final height = painter.height;
  painter.dispose();
  return height;
}

/// `N / M` under the pages, centred; its height is [pageNumberHeight].
class PageNumber extends StatelessWidget {
  /// Creates the number of the zero-based [page] out of [count] pages.
  const new({
    required this.page,
    required this.count,
    required this.style,
    super.key,
  });

  /// Zero-based page of the chapter.
  final int page;

  /// Number of pages of the chapter.
  final int count;

  /// Supplies the colour of the number.
  final ReaderStyle style;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      '${page + 1} / $count',
      key: const Key('page-number'),
      style: _pageNumberStyle(context, style),
    ),
  );
}
