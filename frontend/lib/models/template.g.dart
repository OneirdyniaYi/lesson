// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
part of 'template.dart';

LessonTemplate _$LessonTemplateFromJson(Map<String, dynamic> json) =>
    LessonTemplate(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String,
      content: json['content'] as String,
      description: json['description'] as String,
      isPublic: json['is_public'] as bool,
      ownerId: (json['owner_id'] as num).toInt(),
      ownerName: json['owner_name'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      variables: (json['variables'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
    );

Map<String, dynamic> _$LessonTemplateToJson(LessonTemplate instance) =>
    <String, dynamic>{
      'id': instance.id,
      'title': instance.title,
      'content': instance.content,
      'description': instance.description,
      'is_public': instance.isPublic,
      'owner_id': instance.ownerId,
      'owner_name': instance.ownerName,
      'created_at': instance.createdAt.toIso8601String(),
      'updated_at': instance.updatedAt.toIso8601String(),
      'variables': instance.variables,
    };

TemplateCreateRequest _$TemplateCreateRequestFromJson(
        Map<String, dynamic> json) =>
    TemplateCreateRequest(
      title: json['title'] as String,
      content: json['content'] as String,
      description: json['description'] as String,
      isPublic: json['is_public'] as bool,
    );

Map<String, dynamic> _$TemplateCreateRequestToJson(
        TemplateCreateRequest instance) =>
    <String, dynamic>{
      'title': instance.title,
      'content': instance.content,
      'description': instance.description,
      'is_public': instance.isPublic,
    };

TemplateListResponse _$TemplateListResponseFromJson(
        Map<String, dynamic> json) =>
    TemplateListResponse(
      items: (json['items'] as List<dynamic>)
          .map((e) => LessonTemplate.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num).toInt(),
      page: (json['page'] as num).toInt(),
      size: (json['size'] as num).toInt(),
    );

Map<String, dynamic> _$TemplateListResponseToJson(
        TemplateListResponse instance) =>
    <String, dynamic>{
      'items': instance.items.map((e) => e.toJson()).toList(),
      'total': instance.total,
      'page': instance.page,
      'size': instance.size,
    };
