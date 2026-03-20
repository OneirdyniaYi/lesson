import 'package:json_annotation/json_annotation.dart';

part 'template.g.dart';

@JsonSerializable()
class LessonTemplate {
  final int id;
  final String title;
  final String content; // Markdown，包含 {{变量名}} 占位符
  final String description;
  @JsonKey(name: 'is_public')
  final bool isPublic;
  @JsonKey(name: 'owner_id')
  final int ownerId;
  @JsonKey(name: 'owner_name')
  final String? ownerName;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;
  @JsonKey(name: 'updated_at')
  final DateTime updatedAt;
  final List<String> variables; // 从 content 解析出来的变量列表

  const LessonTemplate({
    required this.id,
    required this.title,
    required this.content,
    required this.description,
    required this.isPublic,
    required this.ownerId,
    this.ownerName,
    required this.createdAt,
    required this.updatedAt,
    required this.variables,
  });

  factory LessonTemplate.fromJson(Map<String, dynamic> json) =>
      _$LessonTemplateFromJson(json);
  Map<String, dynamic> toJson() => _$LessonTemplateToJson(this);
}

@JsonSerializable()
class TemplateCreateRequest {
  final String title;
  final String content;
  final String description;
  @JsonKey(name: 'is_public')
  final bool isPublic;

  const TemplateCreateRequest({
    required this.title,
    required this.content,
    required this.description,
    required this.isPublic,
  });

  factory TemplateCreateRequest.fromJson(Map<String, dynamic> json) =>
      _$TemplateCreateRequestFromJson(json);
  Map<String, dynamic> toJson() => _$TemplateCreateRequestToJson(this);
}

@JsonSerializable()
class TemplateListResponse {
  final List<LessonTemplate> items;
  final int total;
  final int page;
  final int size;

  const TemplateListResponse({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
  });

  bool get hasMore => (page * size) < total;

  factory TemplateListResponse.fromJson(Map<String, dynamic> json) =>
      _$TemplateListResponseFromJson(json);
  Map<String, dynamic> toJson() => _$TemplateListResponseToJson(this);
}
