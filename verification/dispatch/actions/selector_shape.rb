# Keep the selector count separate from the arity of the selected method.
# Classifying an edge does not remove it until dispatch is justified.
require "prism"
require "digest"
require "json"
module SelectorShape
  NAMES=%i[send __send__ method public_method public_send instance_method alias_method define_method try try!].freeze
  def self.read(n)
    return :other unless Prism::CallNode===n && NAMES.include?(n.name)
    return :indirect unless n.name==:send
    args=n.arguments&.arguments
    return :shape unless args && args.one? && !n.block && !n.safe_navigation?
    x=args.first
    return :indeterminate unless Prism::LocalVariableReadNode===x || Prism::CallNode===x
    return :implicit if n.receiver.nil? || Prism::SelfNode===n.receiver
    :explicit
  end

  def self.sites(root)
    files={}
    rows=[]
    Dir.glob("{app,lib}/**/*.rb",base:root).sort.each do |p|
      path=File.join(root,p)
      tree=Prism.parse_file(path)
      raise p unless tree.success?
      files[p]=Digest::SHA256.file(path).hexdigest
      tree.value.breadth_first_search do |n|
        kind=read(n)
        unless kind==:other
          loc=n.location
          rows<<[p,loc.start_line,loc.start_column,loc.end_line,loc.end_column,n.name,kind]
        end
        false
      end
    end
    raise "missing source population" if files.empty?
    {files:,rows:,verified:false,rename:false}
  end
end
if $PROGRAM_NAME==__FILE__
  doc=SelectorShape.sites(ARGV.fetch(0))
  File.write(ARGV.fetch(1),JSON.generate(doc))
  p [doc[:files].size,doc[:rows].map(&:last).tally]
end
