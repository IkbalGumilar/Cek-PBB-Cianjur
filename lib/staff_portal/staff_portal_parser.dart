import 'dart:convert';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;

import 'staff_portal_models.dart';

/// Parser murni (stateless) untuk membongkar respons HTML dan JSON dari Portal Staf (`cianjurkab.v-tax.id`).
class StaffPortalParser {
  StaffPortalParser._();

  static const String _sessionExpiredMessage =
      'Sesi login ke Portal Petugas telah kedaluwarsa. Silakan masuk kembali melalui Menu Petugas.';

  static String? _sessionExpiredError(
    String body, {
    int? statusCode,
    String? location,
  }) {
    return isSessionExpired(body, statusCode: statusCode, location: location)
        ? _sessionExpiredMessage
        : null;
  }

  /// Membongkar payload JSON berbentuk `{"msg": [ {...}, ... ]}` yang umum
  /// dipakai endpoint referensi V-Tax (daftar bank, kecamatan, kelurahan).
  static List<Map<dynamic, dynamic>> _decodeMsgList(String body) {
    try {
      final decoded = jsonDecode(body);
      final list = decoded is Map ? decoded['msg'] : null;
      if (list is! List) return const [];
      return list.whereType<Map>().toList();
    } on FormatException {
      return const [];
    }
  }

  /// Membongkar respons JSON DataTables (`{"data": [ [...], ... ]}`) sekaligus
  /// menjalankan pemeriksaan sesi kedaluwarsa secara konsisten.
  static ({List<List<dynamic>>? rows, String? errorMessage})
  _decodeDataTablesRows(
    String body, {
    int? statusCode,
    String? location,
    required String invalidFormatMessage,
    required String parseErrorMessage,
  }) {
    final expired = _sessionExpiredError(
      body,
      statusCode: statusCode,
      location: location,
    );
    if (expired != null) {
      return (rows: null, errorMessage: expired);
    }
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map || decoded['data'] is! List) {
        return (rows: null, errorMessage: invalidFormatMessage);
      }
      return (
        rows: (decoded['data'] as List).whereType<List>().toList(),
        errorMessage: null,
      );
    } on FormatException {
      return (rows: null, errorMessage: parseErrorMessage);
    }
  }

  static String _cellText(List<dynamic> row, int index) =>
      index < row.length ? stripHtml('${row[index]}') : '';

  static String? extractErrorMessage(String html) {
    final document = html_parser.parse(html);
    final text = document.querySelector('.err-msg')?.text.trim();
    return (text == null || text.isEmpty) ? null : text;
  }

  /// Memeriksa apakah respons server menunjukkan sesi login telah kedaluwarsa atau dialihkan ke halaman login.
  static bool isSessionExpired(
    String html, {
    int? statusCode,
    String? location,
  }) {
    if (statusCode == 302) {
      final loc = location?.toLowerCase() ?? '';
      if (loc.contains('plogin.php') ||
          loc.contains('login') ||
          loc.endsWith('main.php') ||
          loc.isEmpty) {
        return true;
      }
    }
    final lower = html.toLowerCase();
    if (lower.contains('plogin.php') ||
        (lower.contains('name="usr"') && lower.contains('name="pwd"')) ||
        (lower.contains('name="cimage"') && lower.contains('captcha')) ||
        lower.contains('sesi anda telah berakhir') ||
        lower.contains('sesi telah habis') ||
        lower.contains('silahkan login kembali') ||
        lower.contains('session expired')) {
      return true;
    }
    return false;
  }

  static List<BankOption> parseBankJson(String body) {
    return _decodeMsgList(body)
        .map(
          (m) => BankOption(id: '${m['CDC_B_ID']}', name: '${m['CDC_B_NAME']}'),
        )
        .toList();
  }

  static final RegExp _reJumlahOp = RegExp(
    r'''id=["'](?:bb_)?tot_jumlah_op["'][^>]*>([^<]+)<''',
    caseSensitive: false,
  );
  static final RegExp _rePokokKetetapan = RegExp(
    r'''id=["'](?:bb_)?tot_pokok["'][^>]*>([^<]+)<''',
    caseSensitive: false,
  );
  static final RegExp _rePokokBayar = RegExp(
    r'''id=["'](?:tot_pokok_pembayaran|rea_pokok)["'][^>]*>([^<]+)<''',
    caseSensitive: false,
  );
  static final RegExp _reDenda = RegExp(
    r'''id=["'](?:tot_denda|bb_tot_denda|rea_denda)["'][^>]*>([^<]+)<''',
    caseSensitive: false,
  );
  static final RegExp _reTotal = RegExp(
    r'''id=["'](?:tot_penerimaan|bb_tot_penerimaan|rea_penerimaan)["'][^>]*>([^<]+)<''',
    caseSensitive: false,
  );

  /// Baca ringkasan angka (KPI/Totals) dari HTML hasil query Monitoring Wilayah
  /// (baik tab Sudah Bayar, Belum Bayar, maupun Realisasi).
  static MonitoringSummaryTotals? parseSummaryTotals(
    String html, {
    dom.Document? parsedDocument,
  }) {
    if (html.isEmpty) return null;
    final document = parsedDocument ?? html_parser.parse(html);

    String? getText(String id) => document.querySelector('#$id')?.text.trim();

    // 1. Coba tab Sudah Bayar
    var jumlahOpRaw = getText('tot_jumlah_op');
    var pokokKetetapanRaw = getText('tot_pokok');
    var pokokBayarRaw = getText('tot_pokok_pembayaran');
    var dendaRaw = getText('tot_denda');
    var totalRaw = getText('tot_penerimaan');

    // 2. Coba tab Belum Bayar
    if (jumlahOpRaw == null || jumlahOpRaw.isEmpty) {
      jumlahOpRaw = getText('bb_tot_jumlah_op');
      pokokKetetapanRaw = getText('bb_tot_pokok');
      dendaRaw = getText('bb_tot_denda');
      totalRaw = getText('bb_tot_penerimaan');
    }

    // 3. Coba tab Realisasi
    if ((pokokBayarRaw == null || pokokBayarRaw.isEmpty) &&
        (pokokKetetapanRaw == null || pokokKetetapanRaw.isEmpty)) {
      pokokBayarRaw = getText('rea_pokok');
      dendaRaw = getText('rea_denda');
      totalRaw = getText('rea_penerimaan');
    }

    // Fallback: regex scan jika tag berada dalam potongan HTML tanpa body utuh
    jumlahOpRaw ??= _reJumlahOp.firstMatch(html)?.group(1);
    pokokKetetapanRaw ??= _rePokokKetetapan.firstMatch(html)?.group(1);
    pokokBayarRaw ??= _rePokokBayar.firstMatch(html)?.group(1);
    dendaRaw ??= _reDenda.firstMatch(html)?.group(1);
    totalRaw ??= _reTotal.firstMatch(html)?.group(1);

    final summary = MonitoringSummaryTotals(
      jumlahOp: parseAngkaServer(jumlahOpRaw ?? ''),
      pokokKetetapan: parseAngkaServer(pokokKetetapanRaw ?? ''),
      pokokPembayaran: parseAngkaServer(pokokBayarRaw ?? ''),
      denda: parseAngkaServer(dendaRaw ?? ''),
      totalPenerimaan: parseAngkaServer(totalRaw ?? ''),
    );

    return summary.isNotEmpty ? summary : null;
  }

  /// Ambil tabel hasil dari HTML respons server V-Tax.
  /// Mendukung tabel multi-row header, tombol ekspor di atas tabel,
  /// pemisahan table header vs data, dan normalisasi panjang sel per baris
  /// agar DataTable Flutter tidak pernah crash karena mismatch sel.
  static MonitoringTableResult parseGenericTable(
    String html, {
    int? statusCode,
    String? location,
  }) {
    final expired = _sessionExpiredError(
      html,
      statusCode: statusCode,
      location: location,
    );
    if (expired != null) {
      return MonitoringTableResult(errorMessage: expired);
    }
    final document = html_parser.parse(html);
    final summary = parseSummaryTotals(html, parsedDocument: document);
    final tables = document.querySelectorAll('table');
    if (tables.isEmpty) {
      final text = document.body?.text.trim();
      return MonitoringTableResult(
        errorMessage: (text == null || text.isEmpty) ? 'Tidak ada data.' : text,
        summary: summary,
      );
    }

    // Cari tabel utama yang memiliki sel terbanyak
    tables.sort(
      (a, b) => b
          .querySelectorAll('td, th')
          .length
          .compareTo(a.querySelectorAll('td, th').length),
    );
    final table = tables.first;
    final trs = table.querySelectorAll('tr');
    if (trs.isEmpty) {
      return MonitoringTableResult(
        errorMessage: 'Tidak ada data.',
        summary: summary,
      );
    }

    // 1. Cari baris header: prioritaskan <tr> yang memiliki elemen <th>
    dom.Element? headerTr;
    final thRows = trs
        .where((tr) => tr.querySelectorAll('th').isNotEmpty)
        .toList();
    if (thRows.isNotEmpty) {
      headerTr = thRows.reduce(
        (a, b) =>
            a.querySelectorAll('th').length >= b.querySelectorAll('th').length
            ? a
            : b,
      );
    }

    // 2. Kumpulkan calon baris data (kecualikan baris header)
    final candidateRows = <List<String>>[];
    for (final tr in trs) {
      if (tr == headerTr) continue;
      final cells = tr
          .querySelectorAll('td')
          .map((c) => c.text.trim())
          .toList();
      if (cells.isNotEmpty) {
        candidateRows.add(cells);
      }
    }

    // Hitung jumlah kolom data terbanyak (maxCols) dari baris kandidat
    var maxCols = 0;
    for (final r in candidateRows) {
      if (r.length > maxCols) maxCols = r.length;
    }

    List<String> headers = [];
    if (headerTr != null) {
      headers = headerTr
          .querySelectorAll('th, td')
          .map((c) => c.text.trim())
          .toList();
    }

    // Jika tidak ada baris <th> atau baris <th> hanya berisi 1 sel sedangkan data multi-kolom
    if (headers.isEmpty || (maxCols > 1 && headers.length <= 1)) {
      if (candidateRows.isNotEmpty && candidateRows.first.length == maxCols) {
        headers = candidateRows.removeAt(0);
      } else if (maxCols == 5) {
        headers = [
          'No',
          'Desa / Kelurahan',
          'Pagu / Ketetapan',
          'Realisasi',
          '% Realisasi',
        ];
      } else if (maxCols > 0) {
        headers = List.generate(
          maxCols,
          (i) => i == 0 ? 'No' : 'Kolom ${i + 1}',
        );
      }
    }

    // Jika maxCols lebih banyak daripada header yang ada, lengkapi header
    if (maxCols > headers.length) {
      for (var i = headers.length; i < maxCols; i++) {
        headers.add('Kolom ${i + 1}');
      }
    }

    // Bersihkan dan normalisasi panjang sel setiap baris data
    final normalizedRows = <List<String>>[];
    for (final r in candidateRows) {
      // Abaikan baris tombol/judul yang hanya 1 sel jika tabel adalah multi-kolom
      if (maxCols > 1 && r.length <= 1) {
        continue;
      }
      if (headers.isNotEmpty) {
        if (r.length < headers.length) {
          normalizedRows.add([
            ...r,
            ...List.filled(headers.length - r.length, ''),
          ]);
        } else if (r.length > headers.length) {
          normalizedRows.add(r.sublist(0, headers.length));
        } else {
          normalizedRows.add(r);
        }
      } else {
        normalizedRows.add(r);
      }
    }

    final pagingMatch = RegExp(
      r'(\d+)\s*-\s*(\d+)\s+dari\s+([\d\.\,]+)',
    ).firstMatch(html);
    final pageStart = int.tryParse(pagingMatch?.group(1) ?? '') ?? 0;
    final pageEnd = int.tryParse(pagingMatch?.group(2) ?? '') ?? 0;
    final rawTotal =
        pagingMatch?.group(3)?.replaceAll(RegExp(r'[^0-9]'), '') ?? '';
    final totalRecords = int.tryParse(rawTotal) ?? normalizedRows.length;
    final hasNextPage =
        (pageEnd > 0 && pageEnd < totalRecords) ||
        ((html.contains('id="next-page"') ||
                html.contains('name="next-page"')) &&
            pageEnd < totalRecords) ||
        (pagingMatch == null && normalizedRows.length >= 50);

    if (normalizedRows.isEmpty) {
      return MonitoringTableResult(
        errorMessage: 'Tidak ada data.',
        summary: summary,
        totalRecords: totalRecords,
        pageStart: pageStart,
        pageEnd: pageEnd,
        hasNextPage: false,
      );
    }
    return MonitoringTableResult(
      headers: headers,
      rows: normalizedRows,
      summary: summary,
      totalRecords: totalRecords,
      pageStart: pageStart,
      pageEnd: pageEnd,
      hasNextPage: hasNextPage,
    );
  }

  /// Parsing tabel antrean unduhan berkas Excel dari server V-Tax.
  static MonitoringExcelQueueResult parseExcelQueueTable(
    String html, {
    int? statusCode,
    String? location,
  }) {
    final expired = _sessionExpiredError(
      html,
      statusCode: statusCode,
      location: location,
    );
    if (expired != null) {
      return MonitoringExcelQueueResult(errorMessage: expired);
    }
    if (html.isEmpty) {
      return const MonitoringExcelQueueResult(
        errorMessage: 'Tidak ada data antrean.',
      );
    }
    final document = html_parser.parse(html);
    final tables = document.querySelectorAll('table');
    if (tables.isEmpty) {
      final text = document.body?.text.trim();
      return MonitoringExcelQueueResult(
        errorMessage: (text == null || text.isEmpty)
            ? 'Tidak ada data antrean.'
            : text,
      );
    }

    var queueTable = tables.firstWhere((t) {
      final text = t.text.toLowerCase();
      return text.contains('tanggal') &&
          (text.contains('download') || text.contains('filter'));
    }, orElse: () => tables.first);

    final trs = queueTable.querySelectorAll('tr');
    if (trs.isEmpty) {
      return const MonitoringExcelQueueResult(
        errorMessage: 'Tabel antrean kosong.',
      );
    }

    final items = <MonitoringExcelQueueItem>[];
    String? paginationText;

    for (final tr in trs) {
      final tds = tr.querySelectorAll('td');
      if (tds.isEmpty) continue;

      if (tds.length < 5) {
        final rowText = tds.map((c) => c.text.trim()).join(' ').trim();
        if (rowText.contains('dari') ||
            RegExp(r'\d+\s*-\s*\d+').hasMatch(rowText)) {
          paginationText = rowText;
        }
        continue;
      }

      final no = tds[0].text.trim();
      final tanggal = tds[1].text.trim();

      final lis = tds[2].querySelectorAll('li');
      final filterSummary = lis.isNotEmpty
          ? lis
                .map((li) => li.text.trim())
                .where((s) => s.isNotEmpty)
                .join(' • ')
          : tds[2].text.trim().replaceAll(RegExp(r'\s+'), ' ');

      final statusHtml = tds[3].innerHtml;
      final statusText = tds[3].text.trim().toLowerCase();
      final isProcessing =
          statusText.contains('process') ||
          statusText.contains('loading') ||
          statusHtml.contains('Processing') ||
          (!statusHtml.contains('accept.png') &&
              !tds[4].innerHtml.contains('download'));

      final dlAnchor = tds[4].querySelector('a');
      final downloadUrl = dlAnchor?.attributes['href']?.trim();
      String? fileName;
      if (downloadUrl != null && downloadUrl.isNotEmpty) {
        final match = RegExp(r'file=([^&"\s]+)').firstMatch(downloadUrl);
        fileName = match?.group(1);
      }

      String? hapusId;
      final hapusAnchor = tds.length > 5 ? tds[5].querySelector('a') : null;
      final hapusOnclick =
          hapusAnchor?.attributes['onclick'] ??
          (tds.length > 5 ? tds[5].innerHtml : '');
      final hapusMatch = RegExp(
        r"""hapus\s*\(\s*['"]([a-zA-Z0-9_\-]+)['"]\s*\)""",
      ).firstMatch(hapusOnclick);
      hapusId = hapusMatch?.group(1);

      items.add(
        MonitoringExcelQueueItem(
          no: no,
          tanggal: tanggal,
          filterSummary: filterSummary,
          isProcessing: isProcessing,
          downloadUrl: downloadUrl,
          fileName: fileName,
          hapusId: hapusId,
        ),
      );
    }

    if (items.isEmpty && paginationText == null) {
      final msg = queueTable.text.trim();
      return MonitoringExcelQueueResult(
        errorMessage: msg.isNotEmpty
            ? msg
            : 'Belum ada berkas ekspor dalam antrean.',
      );
    }

    return MonitoringExcelQueueResult(
      items: items,
      paginationText: paginationText,
    );
  }

  static void _appendKelurahanOptions(
    Iterable<dom.Element> elements,
    List<KolektifKelurahan> target, {
    bool skipNullOrEmptyText = false,
  }) {
    for (final option in elements) {
      final code = option.attributes['value']?.trim() ?? '';
      final text = option.text.trim();
      if (code.isEmpty) continue;
      if (skipNullOrEmptyText && (code == 'null' || text.isEmpty)) continue;
      if (target.any((o) => o.code == code)) continue;
      target.add(KolektifKelurahan(code: code, name: text));
    }
  }

  static List<KolektifKelurahan> parseKolektifKelurahanOptions(String html) {
    final document = html_parser.parse(html);
    final options = <KolektifKelurahan>[];
    for (final selector in [
      'select#data-kelurahan-group-2',
      'select#data-kelurahan',
    ]) {
      _appendKelurahanOptions(
        document.querySelectorAll('$selector option'),
        options,
      );
      if (options.isNotEmpty) break;
    }
    return options;
  }

  /// Parsing pilihan Desa/Kelurahan dari tag <select id="kelurahan-..."> di halaman Monitoring Wilayah.
  static List<KolektifKelurahan> parseMonitoringKelurahanOptions(String html) {
    final document = html_parser.parse(html);
    final options = <KolektifKelurahan>[];
    _appendKelurahanOptions(
      document.querySelectorAll('select[id*="kelurahan"] option'),
      options,
      skipNullOrEmptyText: true,
    );
    return options;
  }

  static String parseKecamatanNameFromJson(String body, String code) {
    for (final item in _decodeMsgList(body)) {
      if ('${item['id']}'.trim() == code) {
        return rapikanNamaWilayah('${item['name']}');
      }
    }
    return '';
  }

  /// Parsing daftar desa/kelurahan dari respons JSON `showKelurahan()`.
  static List<KolektifKelurahan> parseKelurahanListFromJson(String body) {
    final list = <KolektifKelurahan>[];
    for (final item in _decodeMsgList(body)) {
      if (item['id'] != null && item['name'] != null) {
        final id = '${item['id']}'.trim();
        final name = rapikanNamaWilayah('${item['name']}');
        if (id.isNotEmpty &&
            name.isNotEmpty &&
            !list.any((k) => k.code == id)) {
          list.add(KolektifKelurahan(code: id, name: name));
        }
      }
    }
    return list;
  }

  static KolektifMemberListResult parseKolektifMemberJson(
    String body, {
    int? statusCode,
    String? location,
  }) {
    final decoded = _decodeDataTablesRows(
      body,
      statusCode: statusCode,
      location: location,
      invalidFormatMessage: 'Format respons daftar anggota tidak dikenali.',
      parseErrorMessage:
          'Gagal membaca daftar anggota — format respons tidak sesuai dugaan.',
    );
    if (decoded.errorMessage != null) {
      return KolektifMemberListResult(errorMessage: decoded.errorMessage);
    }

    final members = decoded.rows!.map((row) {
      final checkbox = row.isNotEmpty
          ? html_parser
                .parseFragment('${row[0]}')
                .querySelector('input[value]')
          : null;
      return KolektifMember(
        nop: checkbox?.attributes['value']?.trim().isNotEmpty == true
            ? checkbox!.attributes['value']!.trim()
            : _cellText(row, 1),
        tahunPajak: checkbox?.attributes['year']?.trim().isNotEmpty == true
            ? checkbox!.attributes['year']!.trim()
            : _cellText(row, 2),
        jatuhTempo: _cellText(row, 3),
        namaWp: _cellText(row, 4),
        kecamatan: _cellText(row, 5),
        kelurahan: _cellText(row, 6),
        pokok: _cellText(row, 7),
        denda: _cellText(row, 8),
        total: _cellText(row, 9),
      );
    }).toList();
    if (members.isEmpty) {
      return const KolektifMemberListResult(
        errorMessage: 'Grup ini belum punya anggota.',
      );
    }
    return KolektifMemberListResult(members: members);
  }

  static KolektifActionResult parseKolektifActionJson(
    String body, {
    int? statusCode,
    String? location,
  }) {
    final expired = _sessionExpiredError(
      body,
      statusCode: statusCode,
      location: location,
    );
    if (expired != null) {
      return KolektifActionResult(
        success: false,
        message: expired,
        responsDikenali: false,
      );
    }
    final trimmed = body.trim();
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) {
        final message = decoded['message']?.toString();
        return KolektifActionResult(
          success: decoded['success'] == true,
          message: (message == null || message.isEmpty) ? null : message,
          rawBody: trimmed,
        );
      }
    } on FormatException {
      // Bukan JSON — jatuh ke penanganan di bawah.
    }
    final cuplikan = trimmed.length > 300
        ? '${trimmed.substring(0, 300)}…'
        : trimmed;
    return KolektifActionResult(
      success: false,
      message:
          'Server menjawab dengan format yang tidak dikenali, jadi hasilnya belum pasti. '
          'Periksa dulu daftar grup sebelum mencoba lagi.\n\nJawaban server:\n$cuplikan',
      rawBody: trimmed,
      responsDikenali: false,
    );
  }

  static KolektifListResult parseKolektifGroupsJson(
    String body, {
    int? statusCode,
    String? location,
  }) {
    final decoded = _decodeDataTablesRows(
      body,
      statusCode: statusCode,
      location: location,
      invalidFormatMessage: 'Format respons daftar grup tidak dikenali.',
      parseErrorMessage:
          'Gagal membaca daftar grup — format respons tidak sesuai dugaan.',
    );
    if (decoded.errorMessage != null) {
      return KolektifListResult(errorMessage: decoded.errorMessage);
    }

    final groups = decoded.rows!.map((row) {
      final aksi = _parseKolektifAksiCell(row.isNotEmpty ? '${row[0]}' : '');
      final kel = _parseKolektifKelurahanCell(
        row.length > 8 ? '${row[8]}' : '',
      );
      return KolektifGroup(
        id: aksi.id,
        statusCode: aksi.statusCode,
        canDelete: aksi.canDelete,
        canEdit: aksi.canEdit,
        canPrintSurat: aksi.canPrintSurat,
        kelurahanCode: kel.kode,
        namaGroup: _cellText(row, 1),
        namaKolektor: _cellText(row, 2),
        hpKolektor: _cellText(row, 3),
        anggota: _cellText(row, 4),
        kodeBayar: _cellText(row, 5),
        status: _cellText(row, 6),
        kecamatan: _cellText(row, 7),
        kelurahan: kel.nama,
        keterangan: _cellText(row, 9),
        tanggalKadaluarsa: _cellText(row, 10),
      );
    }).toList();
    if (groups.isEmpty) {
      return const KolektifListResult(errorMessage: 'Tidak ada data.');
    }
    return KolektifListResult(groups: groups);
  }

  static ({
    String id,
    String statusCode,
    bool canDelete,
    bool canEdit,
    bool canPrintSurat,
  })
  _parseKolektifAksiCell(String cellHtml) {
    if (cellHtml.isEmpty) {
      return (
        id: '',
        statusCode: '',
        canDelete: false,
        canEdit: false,
        canPrintSurat: false,
      );
    }
    final fragment = html_parser.parseFragment(cellHtml);
    final id =
        (fragment.querySelector('[group-id]')?.attributes['group-id'] ??
                fragment.querySelector('[group_id]')?.attributes['group_id'] ??
                '')
            .trim();
    final statusCode =
        fragment.querySelector('[status]')?.attributes['status'] ?? '';
    final punyaId = id.isNotEmpty;
    return (
      id: id,
      statusCode: statusCode.trim(),
      canDelete: punyaId && fragment.querySelector('.btn-delete-group') != null,
      canEdit: punyaId && fragment.querySelector('.btn-edit-group') != null,
      canPrintSurat:
          punyaId && fragment.querySelector('.btn-cetak-info-group') != null,
    );
  }

  static ({String nama, String kode}) _parseKolektifKelurahanCell(
    String cellHtml,
  ) {
    if (cellHtml.isEmpty) return (nama: '', kode: '');
    final fragment = html_parser.parseFragment(cellHtml);
    final nama = fragment.querySelector('.nm-kel')?.text.trim();
    final kode = fragment.querySelector('.kd-kel')?.text.trim();
    if (nama != null || kode != null) {
      return (nama: nama ?? '', kode: kode ?? '');
    }
    return (nama: stripHtml(cellHtml), kode: '');
  }

  static String stripHtml(String value) =>
      (html_parser.parseFragment(value).text ?? value).trim();
}
