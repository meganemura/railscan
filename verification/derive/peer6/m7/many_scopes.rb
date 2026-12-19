module ManyScopes
  module_function
  def exercise(dir,scopes,pending)
    results = []
    paths = []
    pending.each do |f|
      owner = Object.const_get(f["owner"])
      name = f["name"]
      ids = "#{name.singularize}_ids"
      ref = owner.reflect_on_association(name.to_sym)
      target = ref.klass
      through = !!ref.options[:through]
      paths << {owner:owner.name,name:,through:,nested:through && ref.nested?,
                singular:through && ref.source_reflection.belongs_to?}

      cases = %w[cold read emptyIds emptyWrite idWrite write warm]
      cases.each do |op|
        instance = owner.create!
        item = target.create!
        begin
          case op
          when "emptyIds" then value = instance.public_send("#{ids}=",[])
          when "emptyWrite" then value = instance.public_send("#{name}=",[])
          when "cold" then value = instance.public_send(ids)
          when "read" then value = instance.public_send(name).to_a
          when "idWrite" then value = instance.public_send("#{ids}=",[item.id])
          when "write" then value = instance.public_send("#{name}=",[item])
          when "warm"
            instance.public_send(name).load
            value = instance.public_send(ids)
          end
        rescue ActiveRecord::ActiveRecordError => e
          results << [owner.name,name,op,"raise",e.class.name]
          next
        end
        if %w[cold warm].include?(op)
          raise [owner,name,op,value].inspect unless Array === value && value.all? { |x| x.nil? || Integer === x }
        else
          raise [owner,name,op,value].inspect unless (value.nil? && op != "read") ||
            (Array === value && value.all? { |x| target === x })
        end
        results << [owner.name,name,op,"normal",value&.size]
      end
    end
    p results.group_by { |r| r[2] }.transform_values { |rs| rs.map { |r| r[3] }.tally }
    p results.select { |r| r[3] == "raise" }.map(&:last).tally
    File.write("#{dir}/scope_paths.json",JSON.generate(paths))
    File.write("#{dir}/scope_results.json",JSON.generate({scopes:,results:}))
  end
end
