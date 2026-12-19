require "sigfactory"
require "sigfactory/scarp_project"
require "scarp"
require "tmpdir"
require "digest"
require "prism"
require "fileutils"

def measure(root,paths,facts,count=13)
  rows = [Sigfactory::Project,Sigfactory::ScarpProject].map do |klass|
    p = klass.new(root)
    p.reading(facts.libraries.loaded)
    results = p.results(paths).to_h do |r|
      ["#{r.owner}##{r.name}",[r.body,*r.returns]]
    end
    files = p.call_files(paths)
    edges = files.flat_map do |file|
      src = File.read("#{root}/#{file.fetch('path')}")
      classes = Prism.parse(src).value.statements.body
      c = classes.first
      raise unless classes.all? { _1.constant_path.slice == c.constant_path.slice }
      file.fetch("calls").map do |call|
        line = call["start"]["line"]
        m = classes.flat_map { _1.body.body }.select { _1.location.start_line <= line && line <= _1.location.end_line }
        raise unless m.one? && call["method_decls"].one?
        ["::#{c.constant_path.slice}##{m.first.name}",call["method_decls"].first,
          call["receiver_type"],line,call["start"]["column"],call["end"]["column"],call["return_type"]]
      end
    end.sort
    raise unless p.failed.empty? && results.size == count && files.size == 3
    [results,edges,files.flat_map { _1["diagnostics"] }]
  end
  raise (rows[0][1]-rows[1][1]).inspect unless rows[0].take(2) == rows[1].take(2)
  [*rows.first.take(2),rows.map(&:last)]
end

def signatures(root)
  Dir.glob("**/*.rbs",base:root).sort.to_h { [_1,Digest::SHA256.file("#{root}/#{_1}").hexdigest] }
end
