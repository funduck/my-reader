import 'dart:io';

import 'package:core/application.dart';
import 'package:core/domain_books.dart';
import 'package:core/ports.dart';
import 'package:test/test.dart';

class _Books implements BookRepository {
  final Map<BookId, Book> items = {};

  @override
  Stream<List<Book>> watchAll() => const Stream.empty();

  @override
  Future<Book?> get(BookId id) async => items[id];

  @override
  Future<Book?> findByContentHash(String contentHash) async => null;

  @override
  Future<void> save(Book book) async => items[book.id] = book;

  @override
  Future<void> remove(BookId id) async => items.remove(id);
}

void main() {
  late Directory tmp;
  late String storage;
  late _Books books;
  late RemoveBook removeBook;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('remove_book_test');
    storage = '${tmp.path}/books';
    Directory(storage).createSync();
    books = _Books();
    removeBook = RemoveBook(books: books, directory: storage);
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  Book book(String filePath) => Book(
    id: const BookId('a'),
    metadata: const BookMetadata(title: 'Dune'),
    format: BookFormat.epub,
    filePath: filePath,
    contentHash: 'h',
    addedAt: DateTime.utc(2024),
  );

  test('removes the book and its file', () async {
    final path = '$storage/h.epub';
    File(path).writeAsStringSync('x');
    await books.save(book(path));

    await removeBook(const BookId('a'));

    expect(books.items, isEmpty);
    expect(File(path).existsSync(), isFalse);
  });

  test('a missing file is not an error', () async {
    await books.save(book('$storage/h.epub'));

    await removeBook(const BookId('a'));

    expect(books.items, isEmpty);
  });

  test('a file that cannot be deleted does not keep the book', () async {
    // A directory in place of the file: File.delete fails on it.
    final path = '$storage/h.epub';
    Directory(path).createSync();
    await books.save(book(path));

    await removeBook(const BookId('a'));

    expect(books.items, isEmpty);
    expect(Directory(path).existsSync(), isTrue);
  });

  test('does not touch files outside the books directory', () async {
    final outside = '${tmp.path}/other.epub';
    File(outside).writeAsStringSync('x');
    await books.save(book(outside));

    await removeBook(const BookId('a'));

    expect(books.items, isEmpty);
    expect(File(outside).existsSync(), isTrue);
  });

  test('an unknown book is ignored', () async {
    await removeBook(const BookId('zzz'));
    expect(books.items, isEmpty);
  });
}
