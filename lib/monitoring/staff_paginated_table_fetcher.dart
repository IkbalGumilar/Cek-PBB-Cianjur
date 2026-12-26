import '../staff_portal_client.dart';
import '../user_friendly_error.dart';
import 'staff_table_row_parser.dart';

/// Callback bertipe untuk mengunduh satu halaman tabel Monitoring Wilayah.
typedef StaffPageFetcher = Future<MonitoringTableResult> Function(int page);

/// Konfigurasi strategi pengunduhan berhalaman (retry, jeda adaptif, batas halaman).
class StaffPaginatedFetchConfig {
  final Duration pacingDelay;
  final Duration retryBaseDelay;
  final int maxRetriesPerPage;
  final int maxPages;
  final Duration slowResponseThreshold;
  final Duration slowResponsePenalty;
  final Duration pausePollInterval;

  const StaffPaginatedFetchConfig({
    this.pacingDelay = const Duration(milliseconds: 350),
    this.retryBaseDelay = const Duration(milliseconds: 1200),
    this.maxRetriesPerPage = 3,
    this.maxPages = 1000,
    this.slowResponseThreshold = const Duration(milliseconds: 2000),
    this.slowResponsePenalty = const Duration(milliseconds: 500),
    this.pausePollInterval = const Duration(milliseconds: 300),
  });
}

/// Snapshot kemajuan tiap halaman yang berhasil diproses.
class StaffPageProgress {
  final int currentPage;
  final int estimatedTotalPages;
  final int totalRawRows;
  final int parsedRowCount;

  const StaffPageProgress({
    required this.currentPage,
    required this.estimatedTotalPages,
    required this.totalRawRows,
    required this.parsedRowCount,
  });
}

/// Hasil agregat pengunduhan seluruh halaman untuk satu jenis tabel (BB / SB).
class StaffPaginatedFetchResult {
  final List<ParsedStaffRow> rows;
  final int totalRawRows;
  final int lastPage;
  final int estimatedTotalPages;
  final String? errorMessage;
  final int? failedPage;
  final bool isCancelled;

  const StaffPaginatedFetchResult({
    required this.rows,
    required this.totalRawRows,
    required this.lastPage,
    required this.estimatedTotalPages,
    this.errorMessage,
    this.failedPage,
    this.isCancelled = false,
  });

  bool get hasError => errorMessage != null;

  /// Format pesan gangguan dengan nomor halaman bila terputus di halaman > 1.
  String? get interruptedErrorMessage {
    if (errorMessage == null) return null;
    if (failedPage == null || failedPage == 1) return errorMessage;
    return 'Terputus di halaman $failedPage: $errorMessage';
  }
}

/// Mesin pengunduhan tabel berhalaman bersama untuk layanan Generate & Sinkronisasi DHKP.
/// Mengenkapsulasi retry dengan backoff linear, kontrol jeda/batal, pacing adaptif,
/// parsing baris melalui [StaffTableRowParser], dan penyimpanan checkpoint halaman.
class StaffPaginatedTableFetcher {
  final StaffPaginatedFetchConfig config;

  const StaffPaginatedTableFetcher({
    this.config = const StaffPaginatedFetchConfig(),
  });

  Future<StaffPaginatedFetchResult> fetchAll({
    required String label,
    required StaffPageFetcher fetchPage,
    int initialPage = 1,
    String? defaultTahun,
    bool Function(ParsedStaffRow row)? rowFilter,
    void Function(int page)? onPageStart,
    void Function(StaffPageProgress progress)? onPageParsed,
    void Function(String status)? onStatus,
    void Function(int nextPage, bool completed)? onCheckpoint,
    bool Function()? shouldCancel,
    bool Function()? isPaused,
    String Function(Object error, int page)? formatError,
  }) async {
    final rows = <ParsedStaffRow>[];
    var page = initialPage < 1 ? 1 : initialPage;
    var lastPage = initialPage > 1 ? initialPage - 1 : 0;
    var estimatedTotalPages = 1;
    var totalRawRows = 0;
    var hasMore = true;

    while (hasMore) {
      if (shouldCancel?.call() ?? false) {
        return StaffPaginatedFetchResult(
          rows: rows,
          totalRawRows: totalRawRows,
          lastPage: lastPage,
          estimatedTotalPages: estimatedTotalPages,
          isCancelled: true,
        );
      }

      while (isPaused?.call() ?? false) {
        await Future.delayed(config.pausePollInterval);
        if (shouldCancel?.call() ?? false) {
          return StaffPaginatedFetchResult(
            rows: rows,
            totalRawRows: totalRawRows,
            lastPage: lastPage,
            estimatedTotalPages: estimatedTotalPages,
            isCancelled: true,
          );
        }
      }

      lastPage = page;
      onPageStart?.call(page);

      final fetched = await _fetchPageWithRetry(
        fetcher: () => fetchPage(page),
        label: label,
        page: page,
        onStatus: onStatus,
        shouldCancel: shouldCancel,
        formatError: formatError,
      );
      final tableResult = fetched.result;

      if (tableResult.errorMessage != null && tableResult.rows.isEmpty) {
        return StaffPaginatedFetchResult(
          rows: rows,
          totalRawRows: totalRawRows,
          lastPage: lastPage,
          estimatedTotalPages: estimatedTotalPages,
          errorMessage: tableResult.errorMessage,
          failedPage: page,
        );
      }

      if (tableResult.rows.isEmpty) break;

      if (tableResult.totalRecords > 0) {
        estimatedTotalPages = (tableResult.totalRecords / 50).ceil();
        if (estimatedTotalPages < 1) estimatedTotalPages = 1;
      }

      totalRawRows += tableResult.rows.length;
      final headers = tableResult.headers;
      for (final row in tableResult.rows) {
        final parsed = StaffTableRowParser.parseRow(
          row,
          headers,
          defaultTahun: defaultTahun,
        );
        if (parsed != null && (rowFilter == null || rowFilter(parsed))) {
          rows.add(parsed);
        }
      }

      onPageParsed?.call(
        StaffPageProgress(
          currentPage: page,
          estimatedTotalPages: estimatedTotalPages,
          totalRawRows: totalRawRows,
          parsedRowCount: rows.length,
        ),
      );

      if (tableResult.hasNextPage && page < config.maxPages) {
        page++;
        onCheckpoint?.call(page, false);
        var adaptiveDelay = config.pacingDelay;
        if (config.pacingDelay > Duration.zero &&
            fetched.elapsed > config.slowResponseThreshold) {
          adaptiveDelay += config.slowResponsePenalty;
        }
        if (adaptiveDelay > Duration.zero) {
          await Future.delayed(adaptiveDelay);
        }
      } else {
        hasMore = false;
        onCheckpoint?.call(page + 1, true);
      }
    }

    return StaffPaginatedFetchResult(
      rows: rows,
      totalRawRows: totalRawRows,
      lastPage: lastPage,
      estimatedTotalPages: estimatedTotalPages,
    );
  }

  Future<({MonitoringTableResult result, Duration elapsed})>
  _fetchPageWithRetry({
    required Future<MonitoringTableResult> Function() fetcher,
    required String label,
    required int page,
    void Function(String status)? onStatus,
    bool Function()? shouldCancel,
    String Function(Object error, int page)? formatError,
  }) async {
    var attempt = 0;
    while (true) {
      attempt++;
      final sw = Stopwatch()..start();
      MonitoringTableResult tableResult;
      try {
        tableResult = await fetcher();
      } catch (e) {
        final message = formatError != null
            ? formatError(e, page)
            : friendlyErrorMessage(
                e,
                fallback: 'Koneksi terganggu saat memuat halaman $page.',
              );
        tableResult = MonitoringTableResult(
          headers: const [],
          rows: const [],
          errorMessage: message,
        );
      }
      sw.stop();

      final hasError =
          tableResult.errorMessage != null && tableResult.rows.isEmpty;
      if (!hasError || attempt > config.maxRetriesPerPage) {
        return (result: tableResult, elapsed: sw.elapsed);
      }

      if (shouldCancel?.call() ?? false) {
        return (result: tableResult, elapsed: sw.elapsed);
      }

      final backoffMs = config.retryBaseDelay.inMilliseconds * attempt;
      onStatus?.call(
        'Server sibuk saat memuat $label Hal $page. Mencoba ulang ($attempt/${config.maxRetriesPerPage})...',
      );
      if (backoffMs > 0) {
        await Future.delayed(Duration(milliseconds: backoffMs));
      }
    }
  }
}
