require_relative "forward_catalog"
base,facts,rails,out=ARGV
rows=JSON.parse(pin("#{base}/view.json","44da796917c878af1dd2164b178c2f00f44725374bbf0fa99fdea3aa66f8292d"))
views=JSON.parse(pin(facts,"b54a88c7de84149beb1087a8c0f31ea1e5f32fbe6ec2c4aba025f780e4a23f0b"))["views"]
sha="637da821b24ef00bd8f222238ddaf984d267c1a19443e5daa99dfe9473e26f6c"
src=pin("#{rails}/capture.rb",sha)
raise unless src.include?("yield\n        output_buffer\n      ensure\n        self.output_buffer = old_buffer")
raise unless pin("#{rails}/buffers.rb","af12183352c3bf98ca2ba19a3b29da5856ae82ba925e72060d6150901f6f4d20").include?("class OutputBuffer")
abort unless system("lean","#{__dir__}/ViewBuffer.lean")
Dir.mkdir(out)
FileUtils.cp_r("#{base}/.",out)
original="(?untyped buf) ?{ (?) -> untyped } -> untyped"
target="[T] (?T buf) ?{ (?) -> untyped } -> (T | ::ActionView::OutputBuffer)"
mod="ActionView::Helpers::CaptureHelper"
name="with_output_buffer"
Dir.glob("#{out}/sig/**/*.rbs").sort.each do |path|
  bytes=File.read(path)
  edits=[]
  RBS::Parser.parse_signature(bytes).last.grep(RBS::AST::Declarations::Interface).each do |d|
    iface=d.name.to_s
    next unless iface.end_with?("::_View")
    owner=iface.delete_prefix("::").delete_suffix("::_View")
    parents=views.select{|v|v["helpers"].include?(owner)}
    d.members.select{|m|m.name.to_s==name}.each do |m|
      active=parents.map{|p|p["helpers"].include?(mod)}
      raise unless branches(m)==[original] && active.any? && active.all?
      loc=m.overloads.first.method_type.location
      edits<<[loc.start_pos,loc.end_pos,target]
      rows<<{iface:,method:name,key:"::#{mod}##{name}",original:,provider:target,active:,
        parents:parents.map{|p|p["owner"]},sha:,changed:true,
        requires:"no non-local break, normal block preserves installed object or leaves OutputBuffer, standard accessor and ensure"}
    end
  end
  edits.sort.reverse_each{|a,z,t|bytes[a...z]=t}
  File.write(path,bytes) unless edits.empty?
end
File.open("#{out}/sig/output_buffer.rbs","wx"){|f|f.puts "class ::ActionView::OutputBuffer\nend"}
File.write("#{out}/view.json",JSON.generate(rows))
