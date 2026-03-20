// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint
part of 'lesson_plan.dart';

LessonPlan _$LessonPlanFromJson(Map<String, dynamic> json) => LessonPlan(
      id: (json['id'] as num).toInt(),
      title: json['title'] as String,
      content: json['content'] as String,
      templateId: (json['template_id'] as num?)?.toInt(),
      templateTitle: json['template_title'] as String?,
      materialId: (json['material_id'] as num?)?.toInt(),
      materialTitle: json['material_title'] as String?,
      ownerId: (json['owner_id'] as num).toInt(),
      status: json['status'] as String,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );

Map<String, dynamic> _$LessonPlanToJson(LessonPlan instance) =>
    <String, dynamic>{
      'id': instance.id,
      'title': instance.title,
      'content': instance.content,
      'template_id': instance.templateId,
      'template_title': instance.templateTitle,
      'material_id': instance.materialId,
      'material_title': instance.materialTitle,
      'owner_id': instance.ownerId,
      'status': instance.status,
      'created_at': instance.createdAt.toIso8601String(),
      'updated_at': instance.updatedAt.toIso8601String(),
    };

LessonPlanCreateRequest _$LessonPlanCreateRequestFromJson(
        Map<String, dynamic> json) =>
    LessonPlanCreateRequest(
      title: json['title'] as String,
      templateId: (json['template_id'] as num?)?.toInt(),
      materialId: (json['material_id'] as num?)?.toInt(),
      variables: Map<String, String>.from(json['variables'] as Map),
      useAi: json['use_ai'] as bool,
    );

Map<String, dynamic> _$LessonPlanCreateRequestToJson(
        LessonPlanCreateRequest instance) =>
    <String, dynamic>{
      'title': instance.title,
      'template_id': instance.templateId,
      'material_id': instance.materialId,
      'variables': instance.variables,
      'use_ai': instance.useAi,
    };

LessonPlanUpdateRequest _$LessonPlanUpdateRequestFromJson(
        Map<String, dynamic> json) =>
    LessonPlanUpdateRequest(
      title: json['title'] as String?,
      content: json['content'] as String?,
    );

Map<String, dynamic> _$LessonPlanUpdateRequestToJson(
        LessonPlanUpdateRequest instance) =>
    <String, dynamic>{
      'title': instance.title,
      'content': instance.content,
    };

LessonPlanListResponse _$LessonPlanListResponseFromJson(
        Map<String, dynamic> json) =>
    LessonPlanListResponse(
      items: (json['items'] as List<dynamic>)
          .map((e) => LessonPlan.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num).toInt(),
      page: (json['page'] as num).toInt(),
      size: (json['size'] as num).toInt(),
    );

Map<String, dynamic> _$LessonPlanListResponseToJson(
        LessonPlanListResponse instance) =>
    <String, dynamic>{
      'items': instance.items.map((e) => e.toJson()).toList(),
      'total': instance.total,
      'page': instance.page,
      'size': instance.size,
    };
