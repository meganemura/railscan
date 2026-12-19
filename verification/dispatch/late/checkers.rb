require_relative "fixtures"
require_relative "unit"
require "fileutils"
require "tmpdir"
require "open3"
require "yaml"

# Isolated downstream trial. Only generated units. The two observer
# alternatives added here are pure literals and are compared by execution.
def sample(src)
  space = Module.new
  seen = []
  trace = TracePoint.new(:return) { |e| seen << e.return_value if e.method_id == :consume && e.defined_class == space::Relay }
  trace.enable { space.module_eval(src) }
  seen
end

Dir.mktmpdir do |dir|
  Dir.chdir(dir) do
    Dir.mkdir("sig")
    File.write("Steepfile", "target :app do\n disable_collection\n check \"trial.rb\"\n signature \"sig\"\nend\n")
    project = +""
    signatures = Array.new(3) { +"" }
    total = changes = 0
    [:immediate,:delayed,:replay,:discard].each do |kind|
      corpus("each").each_with_index do |src,i|
        unit = ClosedUnit.render(src,Late.host(kind))
        proof = ClosedUnit.check(unit,premises:ClosedUnit::PREMISES)
        safe = proof[:keep]
        index = total
        total += 1
        name = "Trial#{index}"
        program = unit.sub("class Ticket; end","class Ticket; def stamp = 1; end")
                      .sub("class Feed;","class Feed; def stamp = :outside; def mark = :collision;")
                      .sub("def consume(item); item; end","def consume(item); item.stamp; end")
        edited = program.sub("def stamp = 1","def mark = 1").sub("item.stamp","item.mark")
        original = sample(program)
        raise unless original && !original.empty? && original.all?(1) == safe
        changed = sample(edited) != original
        raise if changed == safe
        changes += 1 if changed
        project << "module #{name}\n#{program}end\n"
        signatures.each_with_index do |rbs,stage|
          type = (stage == 2 || (stage == 1 && safe)) ? "Ticket" : "untyped"
          rbs << <<~RBS
            module #{name}
              class Ticket
                def stamp: () -> Integer
              end
              class Feed
                def stamp: () -> Symbol
                def mark: () -> Symbol
                def each: () ?{ (untyped) -> untyped } -> untyped
                def fire: () -> untyped
              end
              class Relay
                def run: (untyped) -> untyped
                def consume: (#{type}) -> untyped
              end
            end
          RBS
        end
      end
    end
    File.write("trial.rb",project)
    results = signatures.each_with_index.map do |sig,i|
      File.write("sig/trial.rbs",sig)
      out,status = Open3.capture2e("scarp","check","--calls","--format=json","--output=out.json")
      raise out unless [0,1].include?(status.exitstatus)
      files = JSON.parse(File.read("out.json")).fetch("files")
      file = files.find { _1["path"] == "trial.rb" }
      raise unless file["status"] == "typed"
      calls = file.fetch("calls")
      send_nodes = calls.select { _1["method_name"] == "stamp" }
      raise unless send_nodes.size == total
      typed = send_nodes.count { _1["kind"] == "typed" }
      out,status = Open3.capture2e("steep","check","--no-daemon","-j1","--save-expectations=steep.yml")
      raise out unless File.file?("steep.yml") && status.success?
      steep = YAML.safe_load_file("steep.yml")
      scarp = files.flat_map { |f| f.fetch("diagnostics").map { [f["path"],_1] } }
      raise [scarp.first,steep.inspect[0,250]].inspect unless scarp.empty? && Array(steep).empty?
      warn [i,calls.size,typed,scarp.size,Array(steep).size].inspect
      [calls.map { _1.values_at("start","end","method_name") },scarp,steep,typed]
    end
    raise unless results.map { _1.take(3) }.uniq.one?
    raise unless results.map(&:last) == [0,total - changes,total]
    puts [total,changes,results.map(&:last)].inspect
  end
end
