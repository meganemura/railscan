# frozen_string_literal: true
require "prism"
require "digest"

# A Ruby alias retains the definition installed at the alias statement.
# Match the copied instruction's source rather than the current selector.
module CopiedDefinition
  module_function

  def capture(klass,path)
    (klass.instance_methods(false) + klass.private_instance_methods(false)).filter_map do |name|
      method = klass.instance_method(name)
      next if name == method.original_name || method.owner != klass
      file,line = method.source_location
      next unless file && File.identical?(file,path)
      [name.to_s,{"owner"=>klass.name,"selector"=>name.to_s,"original"=>method.original_name.to_s,
        "line"=>line,"defined_as"=>"alias","sha"=>Digest::SHA256.file(path).hexdigest}]
    end.to_h
  end

  def lookup(source,cls,selector,table)
    return unless Prism::ClassNode === cls && Prism::StatementsNode === cls.body
    candidates = cls.body.body.grep(Prism::DefNode).reject(&:receiver)
    copied = table[selector.to_s]
    if copied
      return unless copied["sha"] == Digest::SHA256.hexdigest(source) && copied["defined_as"] == "alias" &&
        copied["owner"] == cls.constant_path.slice && copied["selector"] == selector.to_s &&
        copied["original"] != copied["selector"]
      candidates.select! { _1.name.to_s == copied["original"] && _1.location.start_line == copied["line"] }
    else
      return if cls.body.body.grep(Prism::AliasMethodNode).any? { !(Prism::SymbolNode === _1.new_name) || _1.new_name.unescaped == selector.to_s }
      candidates.select! { _1.name == selector }
    end
    candidates.first if candidates.one?
  end
end
