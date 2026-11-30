import 'package:flutter/cupertino.dart';

import '../../http/http_client.dart';
import '../../repository/knowledge_tree_data.dart';

class KnowledgeViewModel with ChangeNotifier {
  List<KnowledgeTreeItem> knowledgeTreeList = [];

  Future getKnowledgeTree() async {
    final result = await HttpClient.instance.get<KnowledgeTreeData>(
      '/tree/json',
      converter: (data) {
        return KnowledgeTreeData.fromJson(data as Map<String, dynamic>);
      },
    );
    knowledgeTreeList = result.data;
  }
}
