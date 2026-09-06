class Announcement {
  final String id;
  final String title;
  final String content;
  final String date;
  final String priority; // 'Tinggi', 'Sedang', 'Biasa'

  Announcement({
    required this.id,
    required this.title,
    required this.content,
    required this.date,
    this.priority = 'Biasa',
  });

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: json['id']?.toString() ?? '',
      title: json['title'] ?? '',
      content: json['content'] ?? '',
      date: json['date'] ?? '',
      priority: json['priority'] ?? 'Biasa',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'date': date,
      'priority': priority,
    };
  }
}




