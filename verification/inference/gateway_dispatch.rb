# frozen_string_literal: true
# An isolated fixture can observe lookup in the same process as namespace
# collection. A mixin list alone does not tell which definition wins.
module GatewayDispatch
  module_function
  def install(dir, extra: [])
    names = Sigfactory::Contracts.shipped.flat_map(&:typed).map(&:name).concat(extra).uniq.sort
    source = <<~'APP'
      if defined?(Sigfactory::Reflect::Namespaces)
        tracker = Module.new do
          define_method(:namespace) do |mod, outside: false|
            row = super(mod,outside: outside)
            if !outside && Class === mod
              answers = {}
              rest = {}
              __NAMES__.each do |selector|
                begin
                  method = Module.instance_method(:instance_method).bind_call(mod,selector.to_sym)
                rescue NameError
                  next
                end
                owners = []
                rest[selector] = method.parameters.map { |pair| pair.first.to_s }
                while method
                  owners << [Module.instance_method(:name).bind_call(method.owner),method.original_name.to_s]
                  method = method.super_method
                end
                answers[selector] = owners
              end
              File.open(File.join(Rails.root,".sigfactory","lookup.jsonl"),"a") do |f|
                f.puts JSON.generate([row.fetch(:name),answers,rest])
              end
            end
            row
          end
        end
        Sigfactory::Reflect::Namespaces.prepend(tracker)
      end
    APP
    File.write(File.join(dir,Sigfactory::Init::CONFIG),"\n"+source.sub("__NAMES__") { names.inspect },mode:"a")
  end

  def read(dir, index: 1)
    rows = File.readlines(File.join(dir,".sigfactory/lookup.jsonl")).map { JSON.parse(_1) }
    rows.group_by(&:first).transform_values { |v| v.map { _1.fetch(index) }.uniq.one? ? v.first.fetch(index) : {} }
  end
end
