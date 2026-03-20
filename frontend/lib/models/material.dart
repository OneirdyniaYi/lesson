import 'package:json_annotation/json_annotation.dart';

part 'material.g.dart';

@JsonSerializable()
class TeachingMaterial {
  final int id;
  final String title;
  final String subject;
  final String grade;
  final String content; // Markdown 格式
  @JsonKey(name: 'created_at')
  final DateTime createdAt;
  @JsonKey(name: 'updated_at')
  final DateTime updatedAt;
  @JsonKey(name: 'source_url')
  final String? sourceUrl;
  final String? description;

  const TeachingMaterial({
    required this.id,
    required this.title,
    required this.subject,
    required this.grade,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.sourceUrl,
    this.description,
  });

  factory TeachingMaterial.fromJson(Map<String, dynamic> json) =>
      _$TeachingMaterialFromJson(json);
  Map<String, dynamic> toJson() => _$TeachingMaterialToJson(this);
}

@JsonSerializable()
class MaterialListResponse {
  final List<TeachingMaterial> items;
  final int total;
  final int page;
  final int size;

  const MaterialListResponse({
    required this.items,
    required this.total,
    required this.page,
    required this.size,
  });

  bool get hasMore => (page * size) < total;

  factory MaterialListResponse.fromJson(Map<String, dynamic> json) =>
      _$MaterialListResponseFromJson(json);
  Map<String, dynamic> toJson() => _$MaterialListResponseToJson(this);
}
