require_relative "tail_composition"
stats,records,rows,models = TailComposition.inventory(*ARGV)
before = records.filter_map { |_,p| [p[:key],p] if p }.to_h
_,_,after = TailComposition.solve(rows,models,ARGV.last,incidental:true)
raise unless before.all? { |key,p| after.fetch(key)[:types] == p[:types] }
p [stats,after.size]
(after.keys-before.keys).each { |k| p [k,after[k][:types],after[k][:incidental_blocks]] }
raise unless after.size == 150
api = ControllerOrigins.contracts(ARGV.last)
["return external","break external","return redirect_to('/')"].each do |jump|
  src = "class X; def edit; items.each { #{jump} }; render :edit; end; end"
  row = NormalTailGraph.index("/app/controllers/x.rb"=>src).values.first
  raise if TailComposition.controller(row,api,incidental:true)
end
_,_,without = TailComposition.solve(rows,models,ARGV.last,incidental:true,omit:api.keys)
raise unless ((after.keys-before.keys) & without.keys).empty?
