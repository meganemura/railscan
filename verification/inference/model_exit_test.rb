# frozen_string_literal: true
require_relative "delivery_state"
root,file = ARGV
rows = Inventory.measure(root,File.join(File.dirname(file),"sig"))
items = rows.select { _1[:key].first == "::EditorController" }
raise unless items.size == 9
raise unless items.select { _1[:types].last == "untyped" }.map { _1[:key].last }.sort == [:current,:other]
