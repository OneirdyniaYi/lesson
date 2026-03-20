// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
part of 'site_config.dart';

SiteConfig _$SiteConfigFromJson(Map<String, dynamic> json) => SiteConfig(
      id: (json['id'] as num).toInt(),
      name: json['name'] as String,
      baseUrl: SiteConfig._readBaseUrl(json, 'base_url') as String,
      description: json['description'] as String?,
      selectors: SiteConfig._readSelectors(json, 'selectors') as Map<String, dynamic>,
      isActive: json['is_active'] as bool? ?? true,
      createdAt: json['created_at'] == null
          ? DateTime.now()
          : DateTime.parse(json['created_at'] as String),
    );

Map<String, dynamic> _$SiteConfigToJson(SiteConfig instance) =>
    <String, dynamic>{
      'id': instance.id,
      'name': instance.name,
      'base_url': instance.baseUrl,
      'description': instance.description,
      'selectors': instance.selectors,
      'is_active': instance.isActive,
      'created_at': instance.createdAt.toIso8601String(),
    };

CrawlTask _$CrawlTaskFromJson(Map<String, dynamic> json) => CrawlTask(
      id: json['job_id'] as String? ?? '',
      configId: (json['site_config_id'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'pending',
      progress: (json['crawled_pages'] as num?)?.toInt() ?? 0,
      message: json['error'] as String?,
      createdAt: json['created_at'] == null
          ? null
          : DateTime.parse(json['created_at'] as String),
      finishedAt: json['completed_at'] == null
          ? null
          : DateTime.parse(json['completed_at'] as String),
      itemsCrawled: (json['saved_materials'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$CrawlTaskToJson(CrawlTask instance) =>
    <String, dynamic>{
      'job_id': instance.id,
      'site_config_id': instance.configId,
      'status': instance.status,
      'crawled_pages': instance.progress,
      'error': instance.message,
      'created_at': instance.createdAt?.toIso8601String(),
      'completed_at': instance.finishedAt?.toIso8601String(),
      'saved_materials': instance.itemsCrawled,
    };
