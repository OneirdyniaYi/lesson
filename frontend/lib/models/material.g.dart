// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
part of 'material.dart';

TeachingMaterial _$TeachingMaterialFromJson(Map<String, dynamic> json) =>
    TeachingMaterial(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String,
      subject: json['subject'] as String,
      grade: json['grade'] as String,
      content: json['content'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      sourceUrl: json['source_url'] as String?,
      description: json['description'] as String?,
    );

Map<String, dynamic> _$TeachingMaterialToJson(TeachingMaterial instance) =>
    <String, dynamic>{
      'id': instance.id,
      'title': instance.title,
      'subject': instance.subject,
      'grade': instance.grade,
      'content': instance.content,
      'created_at': instance.createdAt.toIso8601String(),
      'updated_at': instance.updatedAt.toIso8601String(),
      'source_url': instance.sourceUrl,
      'description': instance.description,
    };

MaterialListResponse _$MaterialListResponseFromJson(
        Map<String, dynamic> json) =>
    MaterialListResponse(
      items: (json['items'] as List<dynamic>)
          .map((e) => TeachingMaterial.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num).toInt(),
      page: (json['page'] as num).toInt(),
      size: (json['size'] as num).toInt(),
    );

Map<String, dynamic> _$MaterialListResponseToJson(
        MaterialListResponse instance) =>
    <String, dynamic>{
      'items': instance.items.map((e) => e.toJson()).toList(),
      'total': instance.total,
      'page': instance.page,
      'size': instance.size,
    };
