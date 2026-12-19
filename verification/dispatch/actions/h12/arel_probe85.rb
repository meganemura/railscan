require "active_record"
t = Arel::Table.new("items")
a = t[:title]
i = Arel::InsertManager.new(t)
u = Arel::UpdateManager.new(t)
raise unless a.is_a?(Arel::Attributes::Attribute) && a.eq(1).is_a?(Arel::Nodes::Equality)
raise unless i.insert([]).nil? && i.insert([[a,1]]).equal?(i)
raise unless u.set([]).equal?(u) && u.where(a.eq(1)).equal?(u)
