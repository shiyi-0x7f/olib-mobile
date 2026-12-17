import 'dart:convert';

import 'package:flutter/services.dart';

class BookSite {
  static const assets = 'assets/book-navigator';

  BookSite.fromJson(Map<String, dynamic> json)
    : name = json['name'] as String,
      description = json['desc'] as String,
      group = json['group'] as String,
      url = json['url'] as String,
      official = json['official'] == true,
      logo = json['logo'] as String?,
      accessNote = json['accessNote'] as String? {
    final uri = Uri.parse(url);
    if (!isWebUrl(uri)) {
      throw const FormatException('Invalid book site URL');
    }
  }

  final String name;
  final String description;
  final String group;
  final String url;
  final bool official;
  final String? logo;
  final String? accessNote;

  static bool isWebUrl(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty;

  static bool isWeRead(Uri uri) {
    final host = uri.host.replaceFirst(RegExp(r'\.$'), '');
    return host == 'weread.qq.com' || host.endsWith('.weread.qq.com');
  }

  bool get opensOfficialApp => isWeRead(Uri.parse(url));

  static Future<List<BookSite>> load(AssetBundle bundle) async {
    final text = await bundle.loadString('$assets/sites.json');
    final entries = jsonDecode(text) as List<dynamic>;
    return entries
        .map((item) => BookSite.fromJson(item as Map<String, dynamic>))
        .toList(growable: false);
  }

  bool matches(String query) =>
      query.isEmpty ||
      [
        name,
        description,
        group,
        url,
      ].any((s) => s.toLowerCase().contains(query));
}
