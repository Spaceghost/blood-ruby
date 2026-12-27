# frozen_string_literal: true

# Run with the installed sqlite3 gem on each VM. Keep library versions
# separate from results because the CRuby package includes its own SQLite.
require "sqlite3"
puts [SQLite3::VERSION, SQLite3::SQLITE_LOADED_VERSION].join(" ")
raise "unexpected sqlite3 gem" unless SQLite3::VERSION == "2.5.0"
raise "invalid version" unless SQLite3.libversion == SQLite3::SQLITE_VERSION_NUMBER

db = SQLite3::Database.new(":memory:", strict: true)
db.busy_timeout(100)
db.execute_batch(<<~SQL)
  CREATE TABLE notes(id INTEGER PRIMARY KEY, name TEXT UNIQUE, weight REAL, data BLOB);
  INSERT INTO notes(name) VALUES ('one; two');
SQL
text = "Mañana\u0000東京"
blob = "\x00\xffPNG".b
db.execute("INSERT INTO notes(name, weight, data) VALUES (?, ?, ?)", [text, 2.5, blob])
p [db.last_insert_row_id, db.changes, db.total_changes, db.transaction_active?]
db.prepare("SELECT id, name, weight, data FROM notes WHERE id=:id; SELECT 3") do |s|
  p [s.columns, s.types, s.bind_parameter_count, s.remainder]
  s.bind_params(id: 2)
  GC.start
  row = s.step
  raise "binding changed" unless row == [2, text, 2.5, blob]
  p [row[1].encoding.name, row[3].encoding.name, row[3].bytes, row.map(&:frozen?)]
  p [s.done?, s.step, s.done?, s.step]
  s.reset!.clear_bindings!.bind_param(":id", 1)
  p [s.expanded_sql, s.to_a]
  p [s.column_name(-1), s.column_decltype(10)]
end
p db.execute("SELECT typeof(?), length(?), ?, ?", ["".b, "".b, "", nil])
p db.execute("SELECT ?, ?, ?", [-(2**62), 2**62, 0.125])
p db.execute_batch2("SELECT 0.125, NULL; SELECT 'hi', 7;")
db.results_as_hash = true
p db.get_first_row("SELECT id, name FROM notes WHERE id=?", [1])
p db.execute_batch2("SELECT 1 AS a, 2 AS b;")
p db.get_first_value("SELECT count(*) FROM notes")
db.results_as_hash = false

begin
  db.transaction do
    db.execute("INSERT INTO notes(name) VALUES ('temporary')")
    raise "transaction missing" unless db.transaction_active?
    db.execute("INSERT INTO notes(name) VALUES ('temporary')")
  end
  raise "constraint missing"
rescue SQLite3::ConstraintException => e
  p [e.class, e.code, db.transaction_active?, db.get_first_value("SELECT count(*) FROM notes")]
end
begin
  db.execute('SELECT "not_a_column"')
  raise "double quoted string accepted"
rescue SQLite3::SQLException => e
  p [e.class, e.code]
end
begin
  db.execute("SELCT 10")
rescue SQLite3::SQLException => e
  p [e.class, e.sql, e.sql_offset]
end
begin
  db.execute("SELECT ?", [1, 2])
rescue SQLite3::RangeException => e
  p [e.class, e.code]
end
db.execute("INSERT INTO notes(name) VALUES (?)", ["'); --"])
p db.get_first_value("SELECT name FROM notes WHERE id = 3")
stmt = db.prepare("SELECT name FROM notes ORDER BY id")
db.close
p [db.closed?, stmt.closed?, stmt.step]
stmt.close
begin
  stmt.step
rescue SQLite3::Exception => e
  p [stmt.closed?, e.class]
end
