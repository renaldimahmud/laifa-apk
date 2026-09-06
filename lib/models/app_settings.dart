import 'dart:convert';

class AppSettings {
  bool useGradient;
  int primaryColorValue;
  int secondaryColorValue;
  bool showSlideshow;
  bool showSearchBar;
  bool showCategoryFilter;
  bool showAnnouncements;
  String viewMode; // 'grid' or 'list'
  int gridColumns; // 1 to 4
  List<String> componentOrder;

  AppSettings({
    this.useGradient = true,
    this.primaryColorValue = 0xFF0D47A1,
    this.secondaryColorValue = 0xFF2E7D32,
    this.showSlideshow = true,
    this.showSearchBar = true,
    this.showCategoryFilter = true,
    this.showAnnouncements = true,
    this.viewMode = 'grid',
    this.gridColumns = 2,
    List<String>? componentOrder,
  }) : componentOrder = componentOrder ?? [
          'announcements',
          'slideshow',
          'search',
          'filter',
          'book_list',
        ];

  Map<String, dynamic> toJson() {
    return {
      'useGradient': useGradient,
      'primaryColorValue': primaryColorValue,
      'secondaryColorValue': secondaryColorValue,
      'showSlideshow': showSlideshow,
      'showSearchBar': showSearchBar,
      'showCategoryFilter': showCategoryFilter,
      'showAnnouncements': showAnnouncements,
      'viewMode': viewMode,
      'gridColumns': gridColumns,
      'componentOrder': componentOrder,
    };
  }

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    return AppSettings(
      useGradient: json['useGradient'] ?? true,
      primaryColorValue: json['primaryColorValue'] ?? 0xFF0D47A1,
      secondaryColorValue: json['secondaryColorValue'] ?? 0xFF2E7D32,
      showSlideshow: json['showSlideshow'] ?? true,
      showSearchBar: json['showSearchBar'] ?? true,
      showCategoryFilter: json['showCategoryFilter'] ?? true,
      showAnnouncements: json['showAnnouncements'] ?? true,
      viewMode: json['viewMode'] ?? 'grid',
      gridColumns: json['gridColumns'] ?? 2,
      componentOrder: json['componentOrder'] != null
          ? List<String>.from(json['componentOrder'])
          : ['announcements', 'slideshow', 'search', 'filter', 'book_list'],
    );
  }

  String encode() => jsonEncode(toJson());

  factory AppSettings.decode(String str) => AppSettings.fromJson(jsonDecode(str));
}





