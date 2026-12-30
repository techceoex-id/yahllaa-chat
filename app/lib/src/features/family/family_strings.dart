class FamilyStrings {
  const FamilyStrings._();

  static String language = 'en';

  static const Map<String, Map<String, String>> _texts = {
    'title': {'id': 'Families', 'en': 'Families', 'ar': 'العائلات'},
    'ranking': {'id': 'Ranking', 'en': 'Ranking', 'ar': 'الترتيب'},
    'families': {'id': 'Semua Keluarga', 'en': 'All Families', 'ar': 'كل العائلات'},
    'my_family': {'id': 'Keluarga Saya', 'en': 'My Family', 'ar': 'عائلتي'},
    'search': {'id': 'Cari keluarga...', 'en': 'Search families...', 'ar': 'ابحث عن عائلة...'},
    'create': {'id': 'Buat Keluarga', 'en': 'Create Family', 'ar': 'إنشاء عائلة'},
    'edit': {'id': 'Edit Keluarga', 'en': 'Edit Family', 'ar': 'تعديل العائلة'},
    'delete': {'id': 'Hapus Keluarga', 'en': 'Delete Family', 'ar': 'حذف العائلة'},
    'join': {'id': 'Gabung', 'en': 'Join', 'ar': 'انضمام'},
    'pending': {'id': 'Menunggu persetujuan', 'en': 'Pending approval', 'ar': 'بانتظار الموافقة'},
    'leave': {'id': 'Keluar', 'en': 'Leave', 'ar': 'مغادرة'},
    'report': {'id': 'Laporkan', 'en': 'Report', 'ar': 'إبلاغ'},
    'members': {'id': 'Anggota', 'en': 'Members', 'ar': 'الأعضاء'},
    'requests': {'id': 'Permintaan Bergabung', 'en': 'Join Requests', 'ar': 'طلبات الانضمام'},
    'accept': {'id': 'Terima', 'en': 'Accept', 'ar': 'قبول'},
    'reject': {'id': 'Tolak', 'en': 'Reject', 'ar': 'رفض'},
    'promote': {'id': 'Jadikan Admin', 'en': 'Make Admin', 'ar': 'جعله مشرفاً'},
    'demote': {'id': 'Jadikan Anggota', 'en': 'Make Member', 'ar': 'جعله عضواً'},
    'remove': {'id': 'Keluarkan', 'en': 'Remove', 'ar': 'إزالة'},
    'photo': {'id': 'Foto Keluarga', 'en': 'Family Photo', 'ar': 'صورة العائلة'},
    'change_photo': {'id': 'Ubah Foto', 'en': 'Change Photo', 'ar': 'تغيير الصورة'},
    'remove_photo': {'id': 'Hapus Foto', 'en': 'Remove Photo', 'ar': 'إزالة الصورة'},
    'add_member': {'id': 'Tambah Anggota', 'en': 'Add Member', 'ar': 'إضافة عضو'},
    'member_uid': {'id': 'UID Pengguna', 'en': 'User UID', 'ar': 'معرف المستخدم'},
    'member_removed': {'id': 'Anggota dikeluarkan.', 'en': 'Member removed.', 'ar': 'تمت إزالة العضو.'},
    'member_added': {'id': 'Anggota berhasil ditambahkan.', 'en': 'Member added.', 'ar': 'تمت إضافة العضو.'},
    'confirm_leave': {'id': 'Keluar dari keluarga ini?', 'en': 'Leave this family?', 'ar': 'مغادرة هذه العائلة؟'},
    'confirm_remove': {'id': 'Keluarkan anggota ini dari keluarga?', 'en': 'Remove this member from the family?', 'ar': 'إزالة هذا العضو من العائلة؟'},
    'owner': {'id': 'Pemilik', 'en': 'Owner', 'ar': 'المالك'},
    'admin': {'id': 'Admin', 'en': 'Admin', 'ar': 'مشرف'},
    'member': {'id': 'Anggota', 'en': 'Member', 'ar': 'عضو'},
    'level': {'id': 'Level', 'en': 'Level', 'ar': 'المستوى'},
    'experience': {'id': 'Pengalaman', 'en': 'Experience', 'ar': 'الخبرة'},
    'day': {'id': 'Harian', 'en': 'Daily', 'ar': 'يومي'},
    'week': {'id': 'Mingguan', 'en': 'Weekly', 'ar': 'أسبوعي'},
    'month': {'id': 'Bulanan', 'en': 'Monthly', 'ar': 'شهري'},
    'name': {'id': 'Nama Keluarga', 'en': 'Family Name', 'ar': 'اسم العائلة'},
    'intro': {'id': 'Perkenalan', 'en': 'Introduction', 'ar': 'التعريف'},
    'notice': {'id': 'Pengumuman', 'en': 'Notice', 'ar': 'الإعلان'},
    'price': {'id': 'Harga pembuatan: {price} koin', 'en': 'Creation price: {price} coins', 'ar': 'سعر الإنشاء: {price} عملة'},
    'not_available': {'id': 'Belum tersedia sekarang.', 'en': 'Not available now.', 'ar': 'غير متاح الآن.'},
    'not_in_family': {'id': 'Anda belum bergabung dengan keluarga mana pun.', 'en': 'You are not in a family yet.', 'ar': 'لم تنضم إلى أي عائلة بعد.'},
    'empty': {'id': 'Belum ada keluarga.', 'en': 'No families yet.', 'ar': 'لا توجد عائلات بعد.'},
    'save': {'id': 'Simpan', 'en': 'Save', 'ar': 'حفظ'},
    'cancel': {'id': 'Batal', 'en': 'Cancel', 'ar': 'إلغاء'},
    'confirm_delete': {'id': 'Hapus keluarga ini?', 'en': 'Delete this family?', 'ar': 'حذف هذه العائلة؟'},
    'reason': {'id': 'Alasan', 'en': 'Reason', 'ar': 'السبب'},
    'details': {'id': 'Detail', 'en': 'Details', 'ar': 'التفاصيل'},
    'reason_abuse': {'id': 'Pelecehan', 'en': 'Abuse', 'ar': 'إساءة'},
    'reason_inappropriate_content': {'id': 'Konten tidak pantas', 'en': 'Inappropriate content', 'ar': 'محتوى غير لائق'},
    'reason_fraud': {'id': 'Penipuan', 'en': 'Fraud', 'ar': 'احتيال'},
    'reason_spam': {'id': 'Spam', 'en': 'Spam', 'ar': 'بريد مزعج'},
    'reason_other': {'id': 'Lainnya', 'en': 'Other', 'ar': 'أخرى'},
    'created': {'id': 'Keluarga dibuat.', 'en': 'Family created.', 'ar': 'تم إنشاء العائلة.'},
    'updated': {'id': 'Keluarga diperbarui.', 'en': 'Family updated.', 'ar': 'تم تحديث العائلة.'},
    'deleted': {'id': 'Keluarga dihapus.', 'en': 'Family deleted.', 'ar': 'تم حذف العائلة.'},
    'joined': {'id': 'Permintaan bergabung terkirim.', 'en': 'Join request sent.', 'ar': 'تم إرسال طلب الانضمام.'},
    'left': {'id': 'Anda keluar dari keluarga.', 'en': 'You left the family.', 'ar': 'غادرت العائلة.'},
    'reported': {'id': 'Laporan terkirim.', 'en': 'Report sent.', 'ar': 'تم إرسال البلاغ.'},
    'failed': {'id': 'Terjadi kesalahan.', 'en': 'Something went wrong.', 'ar': 'حدث خطأ.'},
    'rank': {'id': '#{rank}', 'en': '#{rank}', 'ar': '#{rank}'},
    'members_count': {'id': '{count} anggota', 'en': '{count} members', 'ar': '{count} عضو'},
    'not_enough': {'id': 'Koin tidak cukup.', 'en': 'Not enough coins.', 'ar': 'العملات غير كافية.'},
  };

  static String of(String key, [Map<String, String> values = const {}]) {
    final row = _texts[key];
    var text = row == null ? key : (row[language] ?? row['en'] ?? key);
    values.forEach((name, value) => text = text.replaceAll('{$name}', value));
    return text;
  }

  static String number(int value) {
    final digits = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return '${value < 0 ? '-' : ''}$buf';
  }
}
