# frozen_string_literal: true

# A position outside the methods being specialized can select the very
# same RBS overload. Unknown receivers must overlap every possible owner.
module ColumnUses
  module_function
  def inventory(root,receipts = [])
    reports = receipts.map { JSON.parse(File.read(_1)).last }
    unless reports.empty?
      raise unless reports.map { _1["reader"] }.sort == %w[Sigfactory::Project Sigfactory::ScarpProject]
      raise unless reports.all? { _1["entries"].empty? && _1["lost"].empty? }
    end
    Dir["#{root}/{app,test}/**/*.rb"].sort.flat_map do |path|
      source = File.read(path)
      ast = Prism.parse(source)
      raise path unless ast.success?
      uses = []
      ast.value.breadth_first_search do |call|
        if Prism::CallNode === call && [:pluck,:pick].include?(call.name)
          args = call.arguments&.arguments || []
          spread = args.any? { Prism::SplatNode === _1 || Prism::ForwardingArgumentsNode === _1 }
          columns = args.map { Prism::SymbolNode === _1 ? _1.unescaped : nil }
          if spread || columns.any?(&:nil?)
            l = call.location
            key = [path.delete_prefix("#{root}/"),{"line"=>l.start_line,"column"=>l.start_character_column},
                   {"line"=>l.end_line,"column"=>l.end_character_column},call.name.to_s]
            evidence = reports.map do |report|
              next unless report.dig("sources",key.first) == Digest::SHA256.hexdigest(source)
              hits = report["calls"].zip(report["expressions"]).select { _1.first.first == key }
              next unless hits.one? && hits.first.first[1] == "typed"
              hits.first
            end
            receivers = evidence.map do |hit|
              next unless hit
              c,e = hit
              owner = e[2]
              owner if owner&.match?(/\A::[A-Z][\w:]*::ActiveRecord_Relation\z/) && c.last == ["#{owner}##{call.name}"]
            end.uniq
            receiver = receivers.first if receivers.one?
            uses << {selector:call.name,spread:,columns:,site:l.start_offset,evidence:,receiver:receiver,
                     path:path.delete_prefix("#{root}/"),sha:Digest::SHA256.hexdigest(source),expr:call.slice}
          end
        end
        false
      end
      uses
    end
  end
  def overlap?(use,selector,columns)
    return false unless use[:selector] == selector
    return true if use[:spread]
    use[:columns].size == columns.size && use[:columns].zip(columns).all? { |a,b| a.nil? || a == b }
  end
end
