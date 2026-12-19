# frozen_string_literal: true
require_relative "view_default"
root = ARGV.fetch(0)
s,c,v = %w[models/search.rb controllers/search_controller.rb views/search/index.html.erb].map { File.read(File.join(root,"app",_1)) }
run = ->(a,b,d) { ViewDefault.derive(a,b,d,action: :ignore_searx,holder: :@search,field: :@results,reader: :what,template: :index) }
p proof = run.call(s,c,v)
raise unless proof && proof.values_at(:skipped,:zero_yield) == [144,148]
raise if run.call(s,c.sub("{results_count: 0}",'{what: "stories"}'),v)
raise if run.call(s.sub(":comments\n",":stories\n"),c,v)
raise if run.call(s,c.sub("@results = []","@results = [1]"),v)
raise if run.call(s,c,v.sub("@results.each","@results.clear"))
raise if run.call(s,c,"<% @results << 1 %>"+v)
