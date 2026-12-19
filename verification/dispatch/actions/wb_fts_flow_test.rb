require "sqlite3"
db=SQLite3::Database.new(":memory:")
db.execute("CREATE VIRTUAL TABLE docs USING fts5(label, body)")
db.execute("INSERT INTO docs VALUES (?,?)",["note","hello world"])
db.execute("INSERT INTO docs VALUES (?,?)",["absent",nil])
project="highlight(docs, 1, '[', ']')"
def pick(db,cols,term)
  row=db.get_first_row("SELECT #{cols} FROM docs WHERE docs MATCH ?",[term])
  row&.length == 1 ? row.first : row
end
raise unless pick(db,project,"hello")=="[hello] world"
raise unless pick(db,project,"missing").nil?
raise unless pick(db,project,"absent").nil?
raise unless Array===pick(db,project+", label","hello")
db.close
base,full,none,*partial=ARGV
read=->(dir){ %w[searchable searchable/class_methods].flat_map { |f| File.readlines(dir+"/leaf/"+f+".rbs") } }
raise unless read[base]==read[none]
changed=read[full]-read[base]
raise unless changed.size==3 && partial.size==3
raise unless partial.flat_map { |dir| changed-read[dir] }.sort==changed.sort
