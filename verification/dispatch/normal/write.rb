require "sigfactory"
require_relative "normal"

# Independent differential writer for a disposable shop only.
class Experiment < Sigfactory::CLI
  def compare
    project = Sigfactory::Project.open(Dir.pwd)
    declared,facts = declared_facts(project)
    key = @workspace.results_key(facts,project.checked_files)
    base = @workspace.decisions(key) or raise "stale baseline"
    sources = outlines(project,facts)
    writer = ->(decisions) {
      Sigfactory::Signatures.of(facts,declared,sources,@workspace.contracts,decisions,
        written:written(project,facts),calls:@workspace.module_calls(project.checked_files))
    }
    before = writer.call(base)
    sites = []
    rows = JSON.parse(File.read("boot.json"))
    changed = base.methods.map do |m|
      row = rows.find { "::" + _1["name"] == m.owner }
      next m unless row && m.singleton && !m.type
      file = "app/models/" + row.fetch("name").gsub(/([a-z])([A-Z])/,'\1_\2').downcase + ".rb"
      src = File.read(file)
      parsed = Prism.parse(src)
      raise unless parsed.success?
      nodes = parsed.value.statements.body.fetch(0).body.body.grep(Prism::DefNode).select { _1.name.to_s == m.name }
      next m unless nodes.one? && (api = Normal.shape(nodes.first,row.fetch("key")))
      raise unless Digest::SHA256.hexdigest(src) == row.fetch("source")
      needs = Normal.dependencies(api)
      assumed = needs.to_h { [_1,true] }
      type,gaps = Normal.solve(m.owner,api,assumed)
      raise unless type && gaps.empty? && !Normal.solve(m.owner,api,{}).first
      needs.each do |p|
        raise unless Normal.solve(m.owner,api,assumed.except(p)) == [nil,[p]]
      end
      sites << {owner:m.owner,method:m.name,api:,file:,digest:row["source"],span:[nodes.first.location.start_offset,nodes.first.location.end_offset],
        required:needs,conditional:type,accepted:false}
      m.with(type:type,reason:nil,pure:false)
    end
    raise sites.inspect unless sites.size == 10
    after = writer.call(base.with(methods:changed))
    Dir.mkdir("conditional") unless Dir.exist?("conditional")
    held = 0
    delta = after.flat_map do |file,body|
      old = before.fetch(file)
      next [] if old == body
      raise unless old == File.read("sig/sigfactory/#{file}")
      raise unless old.lines.size == body.lines.size
      body = old.lines.zip(body.lines).map do |a,b|
        if a != b && a.include?("%a{forwards_to:")
          held += 1
          a
        else
          b
        end
      end.join
      RBS::Parser.parse_signature(body)
      File.write("conditional/#{file}",body)
      raise unless old.lines.size == body.lines.size
      old.lines.zip(body.lines).reject { |x,y| x == y }
    end
    raise unless held == 20
    raise delta.inspect unless delta.size == sites.size && delta.all? { |x,y| x.end_with?("-> untyped\n") && y.start_with?(x.delete_suffix("untyped\n")) }
    File.write("conditional/sites.json",JSON.pretty_generate(sites))
    puts "withheld #{held} forwards"
    puts delta.map(&:last)
  end
end
Dir.chdir(ARGV.fetch(0))
Experiment.new.compare
