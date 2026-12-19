# frozen_string_literal: true
require_relative "association_lookup_exit"
require "active_record"
def check(body)
  tree = Prism.parse("def read; #{body}; end")
  raise unless tree.success?
  AssociationLookupExit.writes(tree.value.statements.body.first)
end
s = '@x = @list.items.find(params[:id])'
raise unless check(s).last.first.take(3) == ["@list",["items"],"find"]
raise if check(s.sub("find","find_by"))
raise if check(s.sub(".find","&.find"))
raise if check(s.sub("params[:id]","*args"))
raise if check(s+" { true }")
branch = 'if params[:id] == "last"; @x = @list.items.last; else; '+s+'; end'
raise unless check(branch).last.size == 2
raise if check(branch.sub("items.last","others.last"))
ActiveRecord::Base.establish_connection(adapter:"sqlite3",database:":memory:")
db = ActiveRecord::Base.connection
db.create_table(:lists)
db.create_table(:items) { _1.integer :list_id }
class List < ActiveRecord::Base
  has_many :items
end
class Item < ActiveRecord::Base
end
list = List.create!
raise unless list.items.last.nil?
item = list.items.create!
raise unless list.items.find(item.id.to_s) == item
raise unless list.items.find([item.id.to_s]) == [item]
raise unless list.items.find([]) == []
raise if [list].respond_to?(:items)
puts [ActiveRecord.version,"last=nil; scalar, singleton array, empty array preserved"].inspect
