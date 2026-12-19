class DbAdapter
  def initialize(app,rails)
    @app,@rails=app,rails
    src=pin("#{app}/db/schema.rb","2477db73b5890ce2ff046f87e1c0bf62a1c9079fc3d90ce1df0fdbf4178d3408")
    parsed=Prism.parse(src)
    raise unless parsed.success?
    @tables=parsed.value.statements.body.fetch(0).block.body.body.select{|x|Prism::CallNode===x && x.name==:create_table}
    @pins=File.readlines(__FILE__).drop_while{|l|l.strip!="__END__"}.drop(1).to_h{|l|s,p=l.split;[p,s]}
  end
  def resolve(model,a)
    table=model.fetch("table")
    name=a.fetch("name")
    ts=@tables.select{|x|x.arguments.arguments.first.unescaped==table}
    raise table unless ts.one?
    cs=ts.first.block.body.body.select do |x|
      Prism::CallNode===x && x.receiver&.slice=="t" && x.arguments&.arguments&.first&.slice==name.dump
    end
    raise name unless cs.one?
    col=cs.first
    evidence={table:,column:col.slice}
    return evidence.merge(adapter:"json",codec:"text",result:"::String?") if
      col.name==:json && a["type"]=="ActiveRecord::Type::Json"
    path=name=="role" ? "app/models/user/role.rb" : model.fetch("path")
    sha=@pins.fetch(path)
    src=pin("#{path.start_with?("app/") ? @app : @rails}/#{path}",sha)
    expr=src.lines.map(&:strip).grep(/\A(enum|serialize|store) :#{Regexp.escape(name)},/)
    raise path unless expr.one?
    evidence.merge!(source:path,sha:,expr:expr.first)
    case a.fetch("type")
    when "ActiveRecord::Enum::EnumType"
      ordinal=col.name==:integer && expr.first.include?("%i[")
      raise name unless ordinal || (col.name==:string && expr.first.include?(".index_by(&:itself)"))
      evidence.merge(adapter:ordinal ? "enumOrdinal" : "enumString",
        codec:ordinal ? "integer" : "text",result:ordinal ? "::Integer?" : "::String?")
    when "ActiveRecord::Type::Serialized"
      raise name unless col.name==:text && expr.first.match?(/coder: (ActiveRecord::Coders::)?JSON\z/)
      evidence.merge(adapter:"json",codec:"text",result:"::String?")
    else raise name
    end
  end
end
__END__
b9c2a1a362d066a43ac8fcc9cbe7a9c58b1439e28dc531b6c46dd635d17210dc  app/models/account.rb
ab89a3f58ee0cee17cba991f0b0b3cd086bf4ebf8d37d5d238c45a745f57aa05  app/models/access.rb
d5004abb314af07b6c5676dee67bd00e4f55039cd4e92d84232394bc03aca329  app/models/book.rb
82d26a0e4fb2ebe256a8bde52595c42e2f8ab4de46fc0a052c514a0e7bc252b0  app/models/edit.rb
6f8a7af0da0c4b517e15ba447740291d849ebb0f855a3b770ce8c6c2c50328ca  app/models/leaf.rb
dc275166c19a15444938fe90c21cc2dd6b661e2d2a9bb6a5282f7ed88c75266a  app/models/user/role.rb
7b100e9875087c366d75cdc2585c181b93cf86c741acd0c350e814d89a3c2140  activestorage/app/models/active_storage/blob.rb
