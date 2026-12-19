require "prism"
require "digest"
require "json"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
facts = []
Dir["#{root}/app/models/*.rb"].sort.each do |file|
  path = File.basename(file,".rb") + ".rbs"
  base = "tmp/pre-read73/#{path}"
  next unless File.file?(base)
  text = File.read(base)
  tree = Prism.parse_file(file)
  raise unless tree.success?
  changed = false
  tree.value.statements.body.grep(Prism::ClassNode).each do |klass|
    next unless klass.superclass&.slice == "ApplicationRecord"
    owner = klass.constant_path.slice
    next unless owner.match?(/\A[A-Z]\w*\z/)
    main = text[/^class ::#{owner} < ::ApplicationRecord\n.*?^end$/m]
    unsaved = text[/^interface ::#{owner}::_Unsaved\n.*?^end$/m]
    next unless main && unsaved
    klass.body.body.grep(Prism::DefNode).each do |n|
      next if n.receiver || n.parameters || !n.body.is_a?(Prism::StatementsNode) || n.body.body.size != 1
      call = n.body.body.first
      next unless Prism::CallNode === call && !call.receiver && !call.arguments && !call.block
      lhs = "  def #{n.name}: () ?{ (?) -> untyped } -> "
      next unless main.lines.include?(lhs+"untyped\n") && text.scan(lhs).size == 1
      types = [main,unsaved].map do |block|
        lines = block.lines.grep(/ def #{Regexp.escape(call.name.to_s)}:/)
        lines.first[/\(\) -> (::String\??|::Integer\??|bool\??)$/,1] if lines.size == 1
      end
      deps = ["generated_readers","closed_receivers","#{owner}##{call.name}","#{owner}##{n.name}"]
      if types.first&.end_with?("?") && !unsaved.match?(/ def #{Regexp.escape(call.name.to_s)}:/)
        deps << "inherits_base_reader"
        types[1] = types.first
      end
      reason = if types.any?(&:nil?) || types.map { |t| t.delete_suffix("?") }.uniq.size != 1
        "missing_or_incompatible_reader"
      elsif held.intersect?(deps)
        "withdrawn"
      end
      result = types.max_by(&:size) unless reason
      facts << {path:,owner:,method:n.name,reader:call.name,offset:call.location.start_offset,types:,deps:,reason:,result:reason ? nil : result,
                source:Digest::SHA256.file(file).hexdigest,signature:Digest::SHA256.file(base).hexdigest}
      text.sub!(lhs+"untyped\n",lhs+result+"\n") unless reason
      changed = true
    end
  end
  File.write("#{root}/sig/sigfactory/#{path}",text) if changed
end
File.write("#{root}/read73-proof.json",JSON.pretty_generate(facts))
p facts.map { |r| [r[:owner],r[:method],r[:types]] }
