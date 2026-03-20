import 'package:json_annotation/json_annotation.dart';

part 'lesson_plan.g.dart';

@JsonSerializable()
class LessonPlan {
  final int id;
  final String title;
  final String content; // Markdown 格式最终教案
  @JsonKey(name: 'template_id')
  final int? templateId;
  @JsonKey(name: 'template_title')
  final String? templateTitle;
  @JsonKey(name: 'material_id')
  final int? materialId;
  @JsonKey(name: 'material_title')
  final String? materialTitle;
  @JsonKey(name: 'owner_id')
  final int ownerId;
  final String status; // 'draft' | 'completed'
  @JsonKey(name: 'created_at')
  final DateTime createdAt;
  @JsonKey(name: 'updated_at')
  final DateTime updatedAt;

  const LessonPlan({
    required this.id,
    required this.title,
    required this.content,
    this.templateId,
    this.templateTitle,
    this.materialId,
    this.materialTitle,
    required this.ownerId,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  factory LessonPlan.fromJson(Map<String, dynamic> json) =>
      _$LessonPlanFromJson(json);
  Map<String, dynamic> toJson() => _$LessonPlanToJson(this);
}

@JsonSerializable()
class LessonPlanCreateRequest {
  final String title;
  @JsonKey(name: 'template_id')
  final int? templateId;
  @JsonKey(name: 'material_id')
  final int? materialId;
  final Map<String, String> variables;
  @JsonKey(name: 'use_ai')
  final bool useAi;

  const LessonPlanCreateRequest({
    required this.title,
    this.templateId,
    this.materialId,
    required this.variables,
    required this.useAi,
  });

  factory LessonPlanCreateRequest.fromJson(Map<String, dynamic> json) =>
      _$LessonPlanCreateRequestFromJson(json);
  Map<String, dynamic> toJson() => _$LessonPlanCreateRequestToJson(this);
}

@JsonSerializable()
class LessonPlanUpdateRequest {
  final String? title;
  final String? content;

  const LessonPlanUpdateRequest({this.title, this.content});

  factory LessonPlanUpdateRequest.fromJson(Map<String, dynamic> json) =>
      _$LessonPlanUpdateRequestFromJson(json);
  Map<String, dynamic> toJson() => _$LessonPlanUpdateRequestToJson(this);
}

@JsonSerializable()
class LessonPlanListResponse {
  final List<LessonPlan> items;
  final int total;
  final int page;
  final int size;

  const LessonPlanListResponse({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
  });

  bool get hasMore => (page * size) < total;

  factory LessonPlanListResponse.fromJson(Map<String, dynamic> json) =>
      _$LessonPlanListResponseFromJson(json);
  Map<String, dynamic> toJson() => _$LessonPlanListResponseToJson(this);
}
