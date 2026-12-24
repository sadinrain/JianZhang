// Schema shared by Drift creation and the v1 plaintext import.
const schemaV1 = [
  'CREATE TABLE books(id TEXT PRIMARY KEY, name TEXT NOT NULL)',
  'CREATE TABLE accounts(id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, name TEXT NOT NULL, type TEXT NOT NULL, archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN(0,1)), UNIQUE(book_id,name))',
  'CREATE TABLE categories(id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, name TEXT NOT NULL, type TEXT NOT NULL, icon TEXT NOT NULL, sort INTEGER NOT NULL, archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN(0,1)), UNIQUE(book_id,type,name))',
  'CREATE TABLE entries(id TEXT PRIMARY KEY, book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, type TEXT NOT NULL, date TEXT NOT NULL, account_id TEXT NOT NULL REFERENCES accounts(id), category_id TEXT REFERENCES categories(id), target_id TEXT REFERENCES accounts(id), refund_of TEXT REFERENCES entries(id), cents INTEGER NOT NULL, note TEXT NOT NULL)',
  'CREATE TABLE postings(entry_id TEXT NOT NULL REFERENCES entries(id) ON DELETE CASCADE, seq INTEGER NOT NULL, account_id TEXT REFERENCES accounts(id), category_id TEXT REFERENCES categories(id), kind TEXT NOT NULL, cents INTEGER NOT NULL, PRIMARY KEY(entry_id,seq))',
  'CREATE TABLE budgets(book_id TEXT NOT NULL REFERENCES books(id) ON DELETE CASCADE, month TEXT NOT NULL, cents INTEGER NOT NULL CHECK(cents>=0), PRIMARY KEY(book_id,month))',
  'CREATE TABLE prefs(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
  'CREATE INDEX entries_book_date ON entries(book_id,date DESC)',
  'CREATE INDEX postings_account ON postings(account_id)',
];
