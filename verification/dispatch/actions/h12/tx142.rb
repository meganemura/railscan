require "prism"
require "json"
require "digest"
root = ARGV.fetch(0)
held = ENV.fetch("HOLD","").split(",")
facts = []
Dir["#{root}/app/**/*.rb"].sort.each do |file|
  tree = Prism.parse_file(file)
  raise unless tree.success?
  tree.value.breadth_first_search do |node|
    if Prism::CallNode === node && node.name == :transaction && node.receiver && Prism::BlockNode === node.block
      exits = []
      node.block.breadth_first_search do |n|
        exits << [n.type,n.location.start_line] if %i[return_node next_node break_node redo_node retry_node].include?(n.type)
        false
      end
      facts << {file:,pin:Digest::SHA256.file(file).hexdigest,offset:node.location.start_offset,line:node.location.start_line,owner:node.receiver.slice,exits:}
    end
    false
  end
end
deps = %w[ordinary_transaction rollback_nil standard_yield no_nonlocal_break]
text = File.read("tmp/pre-tx142.rbs")
unless held.intersect?(deps)
  text.sub!("def transaction: (**untyped options)", "def transaction: [A] (**untyped options) { (untyped) -> A } -> A?\n                 | (**untyped options)") or raise
end
File.write("#{root}/sig/sigfactory/active_record/transactions/class_methods.rbs",text)
File.write("#{root}/tx142-proof.json",JSON.pretty_generate({facts:,held:,deps:}))
p facts.map { |r| r[:exits] }.reject(&:empty?)
