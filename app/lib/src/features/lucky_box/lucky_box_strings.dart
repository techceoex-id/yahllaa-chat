/// Teks fitur Lucky Box dalam bahasa yang dikirim fitur ini (Indonesia, Inggris, Arab). Bahasa diatur modul saat mulai
/// dan setiap ganti bahasa; bahasa yang tidak ada di sini membaca Inggris.
class LuckyBoxStrings {
  const LuckyBoxStrings._();

  static const String luckyBox = "Lucky Box";

  static String language = 'en';

  static const Map<String, Map<String, String>> _texts = {
    'title': {'id': 'Lucky Box', 'en': 'Lucky Box', 'ar': 'صندوق الحظ'},
    'arena': {'id': 'Arena Lucky Box', 'en': 'Lucky Box Arena', 'ar': 'ساحة Lucky Box'},
    'room_boxes': {'id': 'Kotak di Room Ini', 'en': 'Boxes in This Room', 'ar': 'صناديق هذه الغرفة'},
    'send_box': {'id': 'Kirim Kotak', 'en': 'Send a Box', 'ar': 'إرسال صندوق'},
    'history': {'id': 'Riwayat', 'en': 'History', 'ar': 'السجل'},
    'refresh': {'id': 'Muat ulang', 'en': 'Refresh', 'ar': 'تحديث'},
    'empty': {'id': 'Belum ada kotak terbuka.', 'en': 'No open boxes yet.', 'ar': 'لا توجد صناديق مفتوحة بعد.'},
    'normal': {'id': 'Normal', 'en': 'Normal', 'ar': 'عادي'},
    'super': {'id': 'Super', 'en': 'Super', 'ar': 'سوبر'},
    'catch': {'id': 'Tangkap +{coins}', 'en': 'Catch +{coins}', 'ar': 'افتح +{coins}'},
    'open': {'id': 'Buka', 'en': 'Open', 'ar': 'فتح'},
    'join_draw': {'id': 'Ikut Undian', 'en': 'Join the Draw', 'ar': 'انضم إلى السحب'},
    'remaining_count': {'id': 'Sisa {count}', 'en': '{count} left', 'ar': 'المتبقي {count}'},
    'quantity': {'id': 'Jumlah', 'en': 'Quantity', 'ar': 'الكمية'},
    'tab_normal': {'id': 'Lucky Box', 'en': 'Lucky Box', 'ar': 'صندوق الحظ'},
    'tab_super': {'id': 'Super Box', 'en': 'Super Box', 'ar': 'صندوق سوبر'},
    'send_hint': {'id': 'Siapa pun yang membuka Lucky Box bisa mendapatkan koin emas, waktu kotak {duration}.', 'en': 'Anyone who opens the Lucky Box can get gold coins, box time is {duration}.', 'ar': 'أي شخص يفتح صندوق الحظ يمكنه الحصول على جولد كوين وقت الصندوق هو {duration}'},
    'hour_unit': {'id': 'jam', 'en': 'hours', 'ar': 'ساعة'},
    'minute_unit': {'id': 'menit', 'en': 'minutes', 'ar': 'دقيقة'},
    'join_super': {'id': 'Ikut Daftar', 'en': 'Join List', 'ar': 'انضم للقائمة'},
    'your_box': {'id': 'Kotak Anda', 'en': 'Your box', 'ar': 'صندوقك'},
    'catchers': {'id': '{used}/{total} penangkap', 'en': '{used}/{total} catchers', 'ar': '{used}/{total} مشاركين'},
    'share_each': {'id': 'Per penangkap {coins}', 'en': '{coins} each', 'ar': '{coins} لكل مشارك'},
    'ends_in': {'id': 'Sisa {time}', 'en': '{time} left', 'ar': 'متبقي {time}'},
    'expired': {'id': 'Waktu habis', 'en': 'Expired', 'ar': 'انتهى الوقت'},
    'coins': {'id': 'Koin', 'en': 'Coins', 'ar': 'الكوينز'},
    'super_banner': {'id': 'Pemenang Super Box', 'en': 'Super Box winners', 'ar': 'فائزو صندوق السوبر'},
    'super_banner_line': {'id': '{count} pemenang · {coins} koin', 'en': '{count} winners · {coins} coins', 'ar': '{count} فائز · {coins} كوينز'},
    'send_to': {'id': 'Kirim ke', 'en': 'Send to', 'ar': 'إرسال إلى'},
    'to_global': {'id': 'Global (Arena)', 'en': 'Global (Arena)', 'ar': 'عام (الساحة)'},
    'to_room': {'id': 'Room ini', 'en': 'This room', 'ar': 'هذه الغرفة'},
    'to_global_hint': {'id': 'Tampil di arena dan semua room publik', 'en': 'Shows in the arena and all public rooms', 'ar': 'يظهر في الساحة وكل الغرف العامة'},
    'banner_global': {'id': 'Lucky Box Global!', 'en': 'Global Lucky Box!', 'ar': 'صندوق الحظ العام!'},
    'banner_super': {'id': 'Super Box!', 'en': 'Super Box!', 'ar': 'صندوق سوبر!'},
    'banner_sent': {'id': '{name} mengirim {coins} koin', 'en': '{name} sent {coins} coins', 'ar': '{name} أرسل {coins} كوينز'},
    'banner_tap': {'id': 'Ketuk untuk buka arena', 'en': 'Tap to open the arena', 'ar': 'اضغط لفتح الساحة'},
    'banner_fly_sent': {'id': '{name} kirim lucky bag {coins}>>', 'en': '{name} sent lucky bag {coins}>>', 'ar': '{name} أرسل كيس حظ {coins}>>'},
    'claim_dialog_title': {'id': 'Lucky Bag', 'en': 'Lucky Bag', 'ar': 'Lucky Bag'},
    'claim_dialog_from': {'id': 'lucky bag koin dari "{name}"', 'en': 'coin lucky bag from "{name}"', 'ar': 'كيس الحظ كوينز من "{name}"'},
    'claim_dialog_won': {'id': 'Selamat~~Anda mendapatkan {coins} koin! Koin emas akan langsung masuk ke dompet Anda.', 'en': 'Congratulations~~You got {coins} coins! Gold coins will go straight to your wallet.', 'ar': 'مبروك~~حصلت على {coins} كوينز! ستذهب الكوينز الذهبية مباشرة إلى محفظتك.'},
    'claim_dialog_joined': {'id': 'Anda berhasil masuk daftar tunggu Super Box dari "{name}".', 'en': 'You joined the Super Box waiting list from "{name}".', 'ar': 'انضممت إلى قائمة صندوق السوبر من "{name}".'},
    'claim_dialog_thanks': {'id': 'Terima kasih', 'en': 'Thank you', 'ar': 'شكراً'},
    'claim_dialog_more': {'id': 'Lihat lebih banyak >', 'en': 'See more >', 'ar': 'شاهد المزيد >'},
    'claim_notice': {'id': 'Saya mendapatkan {coins} koin', 'en': 'I got {coins} coins', 'ar': 'حصلت على {coins} كوينز'},
    'biggest_badge': {'id': 'Pembagian terbesar!', 'en': 'Biggest share!', 'ar': 'أكبر نصيب!'},
    'not_ready': {'id': 'Hitung mundur belum selesai. Tunggu sampai waktunya habis.', 'en': 'The countdown is not finished yet. Wait until it ends.', 'ar': 'لم ينته العد التنازلي بعد. انتظر حتى ينتهي.'},
    'opens_in': {'id': 'Buka dalam {time}', 'en': 'Opens in {time}', 'ar': 'يفتح خلال {time}'},
    'send_summary': {'id': 'Total {coins} koin · {count} penerima · min {min} koin/orang', 'en': 'Total {coins} coins · {count} recipients · min {min} coins/person', 'ar': 'الإجمالي {coins} كوينز · {count} مستلم · الحد الأدنى {min} كوينز/شخص'},
    'choose_type': {'id': 'Pilih jenis kotak', 'en': 'Choose a box type', 'ar': 'اختر نوع الصندوق'},
    'choose_count': {'id': 'Jumlah penangkap: {count}', 'en': 'Catchers: {count}', 'ar': 'عدد المشاركين: {count}'},
    'send': {'id': 'Kirim', 'en': 'Send', 'ar': 'إرسال'},
    'cancel': {'id': 'Batal', 'en': 'Cancel', 'ar': 'إلغاء'},
    'not_enough_coins': {'id': 'Koin tidak cukup.', 'en': 'Not enough coins.', 'ar': 'الكوينز غير كافية.'},
    'send_failed': {'id': 'Gagal mengirim kotak.', 'en': 'Could not send the box.', 'ar': 'تعذّر إرسال الصندوق.'},
    'pick_failed': {'id': 'Gagal menangkap kotak.', 'en': 'Could not catch the box.', 'ar': 'تعذّر فتح الصندوق.'},
    'sent': {'id': 'Kotak terkirim.', 'en': 'Box sent.', 'ar': 'تم إرسال الصندوق.'},
    'picked': {'id': 'Anda dapat {coins} koin!', 'en': 'You got {coins} coins!', 'ar': 'حصلت على {coins} كوينز!'},
    'joined': {'id': 'Anda masuk daftar tunggu Super Box.', 'en': 'You joined the Super Box waiting list.', 'ar': 'انضممت إلى قائمة صندوق السوبر.'},
    'history_empty': {'id': 'Belum ada riwayat.', 'en': 'No history yet.', 'ar': 'لا يوجد سجل بعد.'},
    'history_sent': {'id': 'Dikirim', 'en': 'Sent', 'ar': 'أُرسل'},
    'history_picked': {'id': 'Ditangkap', 'en': 'Caught', 'ar': 'تم فتحه'},
    'won': {'id': 'Menang {coins}', 'en': 'Won {coins}', 'ar': 'ربح {coins}'},
    'waiting_draw': {'id': 'Menunggu undian', 'en': 'Waiting for the draw', 'ar': 'بانتظار السحب'},
    'picks_title': {'id': 'Daftar Pengklaim', 'en': 'Claimers', 'ar': 'المطالبون'},
    'no_picks': {'id': 'Belum ada yang klaim.', 'en': 'No one has claimed yet.', 'ar': 'لم يطالب أحد بعد.'},
    'claimed': {'id': 'Sudah Diklaim', 'en': 'Claimed', 'ar': 'تمت المطالبة'},
    'view_list': {'id': 'Lihat Daftar', 'en': 'View List', 'ar': 'عرض القائمة'},
    'you': {'id': 'Anda', 'en': 'You', 'ar': 'أنت'},
    'close': {'id': 'Tutup', 'en': 'Close', 'ar': 'إغلاق'},
    'not_won': {'id': 'Tidak menang', 'en': 'Not selected', 'ar': 'لم يتم اختياره'},
  };

  static String of(String key, [Map<String, String> values = const {}]) {
    final row = _texts[key];
    var text = row == null ? key : (row[language] ?? row['en'] ?? key);
    values.forEach((name, value) => text = text.replaceAll('{$name}', value));
    return text;
  }

  static String coins(int value) {
    final digits = value.abs().toString();
    final buf = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buf.write(',');
      buf.write(digits[i]);
    }
    return '${value < 0 ? '-' : ''}$buf';
  }

  static String duration(int seconds) {
    if (seconds <= 0) return '00:00:00';
    final h = (seconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String clock(int seconds) {
    final safe = seconds > 0 ? seconds : 0;
    final h = safe ~/ 3600;
    final m = ((safe % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String shortClock(int seconds) {
    final safe = seconds > 0 ? seconds : 0;
    final h = safe ~/ 3600;
    final m = ((safe % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (safe % 60).toString().padLeft(2, '0');
    if (h > 0) return '${h.toString().padLeft(2, '0')}:$m:$s';
    return '$m:$s';
  }

  static String durationText(int minutes) {
    final safe = minutes > 0 ? minutes : 1;
    final hours = safe ~/ 60;
    final rest = safe % 60;
    if (hours <= 0) return '$safe ${of('minute_unit')}';
    if (rest == 0) return '$hours ${of('hour_unit')}';
    return '$hours ${of('hour_unit')} $rest ${of('minute_unit')}';
  }
}
