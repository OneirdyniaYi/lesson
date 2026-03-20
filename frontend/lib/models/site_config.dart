import 'dart:convert';
import 'package:json_annotation/json_annotation.dart';

part 'site_config.g.dart';

@JsonSerializable()
class SiteConfig {
  final int id;
  final String name;
  @JsonKey(name: 'base_url', readValue: _readBaseUrl)
  final String baseUrl;
  final String? description;
  @JsonKey(name: 'selectors', readValue: _readSelectors)
  final Map<String, dynamic> selectors;
  @JsonKey(name: 'is_active')
  final bool isActive;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const SiteConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.description,
    required this.selectors,
    required this.isActive,
    required this.createdAt,
  });

  /// Read base_url from either 'base_url' or 'target_url' (legacy).
  static Object? _readBaseUrl(Map json, String key) {
    return json['base_url'] ?? json['target_url'] ?? '';
  }

  /// Read selectors from either 'selectors' or 'css_selectors' (legacy).
  static Object? _readSelectors(Map json, String key) {
    return json['selectors'] ?? json['css_selectors'] ?? {};
  }

  factory SiteConfig.fromJson(Map<String, dynamic> json) =>
      _$SiteConfigFromJson(json);
  Map<String, dynamic> toJson() => _$SiteConfigToJson(this);

  /// Return selectors as pretty-printed JSON string for editing.
  String get selectorsJson {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(selectors);
  }
}

@JsonSerializable()
class CrawlTask {
  @JsonKey(name: 'job_id')
  final String id;
  @JsonKey(name: 'site_config_id')
  final int configId;
  final String status; // 'pending' | 'running' | 'completed' | 'failed'
  @JsonKey(name: 'crawled_pages', defaultValue: 0)
  final int progress;
  @JsonKey(name: 'error')
  final String? message;
  @JsonKey(name: 'created_at')
  final DateTime? createdAt;
  @JsonKey(name: 'completed_at')
  final DateTime? finishedAt;
  @JsonKey(name: 'saved_materials', defaultValue: 0)
  final int itemsCrawled;

  const CrawlTask({
    required this.id,
    required this.configId,
    required this.status,
    this.progress = 0,
    this.message,
    this.createdAt,
    this.finishedAt,
    this.itemsCrawled = 0,
  });

  bool get isRunning => status == 'running' || status == 'pending';
  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';

  factory CrawlTask.fromJson(Map<String, dynamic> json) =>
      _$CrawlTaskFromJson(json);
  Map<String, dynamic> toJson() => _$CrawlTaskToJson(this);
}
