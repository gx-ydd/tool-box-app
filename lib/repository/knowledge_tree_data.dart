class KnowledgeTreeData {
  const KnowledgeTreeData({
    this.data = const <KnowledgeTreeItem>[],
    this.errorCode = -1,
    this.errorMsg = '',
  });

  factory KnowledgeTreeData.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];

    return KnowledgeTreeData(
      data: rawData is List
          ? rawData
          .whereType<Map>()
          .map(
            (item) => KnowledgeTreeItem.fromJson(
          Map<String, dynamic>.from(item),
        ),
      )
          .toList()
          : <KnowledgeTreeItem>[],
      errorCode: _parseInt(
        json['errorCode'],
        defaultValue: -1,
      ),
      errorMsg: json['errorMsg']?.toString() ?? '',
    );
  }

  final List<KnowledgeTreeItem> data;
  final int errorCode;
  final String errorMsg;

  bool get isSuccess => errorCode == 0;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'data': data.map((item) => item.toJson()).toList(),
      'errorCode': errorCode,
      'errorMsg': errorMsg,
    };
  }
}

class KnowledgeTreeItem {
  const KnowledgeTreeItem({
    this.articleList = const <dynamic>[],
    this.author = '',
    this.children = const <KnowledgeTreeItem>[],
    this.courseId = 0,
    this.cover = '',
    this.desc = '',
    this.id = 0,
    this.lisense = '',
    this.lisenseLink = '',
    this.name = '',
    this.order = 0,
    this.parentChapterId = 0,
    this.type = 0,
    this.userControlSetTop = false,
    this.visible = 1,
  });

  factory KnowledgeTreeItem.fromJson(
      Map<String, dynamic> json,
      ) {
    final rawArticleList = json['articleList'];
    final rawChildren = json['children'];

    return KnowledgeTreeItem(
      articleList: rawArticleList is List
          ? List<dynamic>.from(rawArticleList)
          : <dynamic>[],
      author: json['author']?.toString() ?? '',
      children: rawChildren is List
          ? rawChildren
          .whereType<Map>()
          .map(
            (item) => KnowledgeTreeItem.fromJson(
          Map<String, dynamic>.from(item),
        ),
      )
          .toList()
          : <KnowledgeTreeItem>[],
      courseId: _parseInt(json['courseId']),
      cover: json['cover']?.toString() ?? '',
      desc: json['desc']?.toString() ?? '',
      id: _parseInt(json['id']),
      lisense: json['lisense']?.toString() ?? '',
      lisenseLink: json['lisenseLink']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      order: _parseInt(json['order']),
      parentChapterId: _parseInt(json['parentChapterId']),
      type: _parseInt(json['type']),
      userControlSetTop: _parseBool(
        json['userControlSetTop'],
      ),
      visible: _parseInt(
        json['visible'],
        defaultValue: 1,
      ),
    );
  }

  final List<dynamic> articleList;
  final String author;

  /// 子分类继续使用当前模型，支持递归结构
  final List<KnowledgeTreeItem> children;

  final int courseId;
  final String cover;
  final String desc;
  final int id;
  final String lisense;
  final String lisenseLink;
  final String name;
  final int order;
  final int parentChapterId;
  final int type;
  final bool userControlSetTop;
  final int visible;

  /// 当前节点是否可见
  bool get isVisible => visible != 0;

  /// 获取可见的子分类，并按照 order 排序
  List<KnowledgeTreeItem> get visibleChildren {
    final result = children
        .where((item) => item.isVisible)
        .toList();

    result.sort(
          (a, b) => a.order.compareTo(b.order),
    );

    return result;
  }

  /// 将子分类名称拼接成页面展示文字
  String get childrenNameText {
    return visibleChildren
        .map((item) => item.name)
        .where((name) => name.isNotEmpty)
        .join('   ');
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'articleList': articleList,
      'author': author,
      'children': children
          .map((item) => item.toJson())
          .toList(),
      'courseId': courseId,
      'cover': cover,
      'desc': desc,
      'id': id,
      'lisense': lisense,
      'lisenseLink': lisenseLink,
      'name': name,
      'order': order,
      'parentChapterId': parentChapterId,
      'type': type,
      'userControlSetTop': userControlSetTop,
      'visible': visible,
    };
  }

  @override
  String toString() {
    return 'KnowledgeTreeItem('
        'id: $id, '
        'name: $name, '
        'children: ${children.length}'
        ')';
  }
}

int _parseInt(
    dynamic value, {
      int defaultValue = 0,
    }) {
  if (value is int) {
    return value;
  }

  if (value is num) {
    return value.toInt();
  }

  return int.tryParse(
    value?.toString() ?? '',
  ) ??
      defaultValue;
}

bool _parseBool(dynamic value) {
  if (value is bool) {
    return value;
  }

  if (value is num) {
    return value != 0;
  }

  final stringValue = value
      ?.toString()
      .trim()
      .toLowerCase();

  return stringValue == 'true' || stringValue == '1';
}