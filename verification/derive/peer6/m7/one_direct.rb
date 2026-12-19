module OneDirect
  def self.check(dir,models)
    rows = models.flat_map do |owner,body|
      k = Object.const_get(owner)
      body.grep(Prism::CallNode).filter_map do |node|
        next unless node.name == :has_one && !node.receiver
        sym,*args = node.arguments.arguments
        raise node.slice unless args.all? { |x| Prism::KeywordHashNode === x }
        name = sym.unescaped
        r = k.reflect_on_association(name.to_sym)
        r.check_validity!
        t = r.klass
        key = r.foreign_key
        raise node.slice unless r.macro == :has_one && r.chain.one? && k.primary_key == "id" &&
          k.type_for_attribute("id").type == :integer && t.type_for_attribute(key).type == :integer &&
          (!r.type || t.type_for_attribute(r.type).type == :string)
        names = [name,"#{name}=","reload_#{name}","build_#{name}","create_#{name}","create_#{name}!","reset_#{name}"]
        blocked = names.select do |m|
          k.instance_method(m).owner != k.send(:generated_association_methods) ||
            body.grep(Prism::DefNode).any? { |d| d.name.to_s == m && !d.receiver }
        end
        names.each do |m|
          next if blocked.include?(m)
          obj = k.create!
          v = obj.public_send(m,*(m.end_with?("=") ? [t.new] : []))
          expected = [name,"reload_#{name}","reset_#{name}"].include?(m) ? NilClass : t
          raise [owner,m,v].inspect unless v.is_a?(expected)
          next unless m.end_with?("=")
          raise unless k.create!.public_send(m,nil).nil?
          begin
            raise unless obj.public_send(m,nil).nil?
          rescue ActiveRecord::StatementInvalid => e
            raise unless key == "id" && e.cause.is_a?(SQLite3::MismatchException)
            warn "#{owner}##{m} cannot clear shared primary key"
          end
        end
        {owner:,name:,key:,target:t.name,binding:"Generated",blocked:,source:node.slice,discriminator:r.type}
      end
    end
    raise unless rows.size == 11
    File.write("#{dir}/one.json",JSON.pretty_generate(rows))
    p rows.map { |r| [r[:owner],r[:name],r[:blocked]] }
  end
end
