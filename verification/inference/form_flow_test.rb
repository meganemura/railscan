require_relative "form_flow"
sample = {
  "app/views/new.html.erb"=>'<%= edit(book) do |f| %><%= f.area :text %><% end %>',
  "app/helpers/editor.rb"=>"module Editor; def edit(book, &); form_with(model: book, &); end; def area(record, name); record.lookup(name); end; end",
  "lib/ext.rb"=>"class ActionView::Helpers::FormBuilder; def area(method); @template.area(@object, method); end; end",
  "app/controllers/files.rb"=>"class Files; def read; @record.lookup(params[:field]); end; end",
  "app/models/document.rb"=>"class Document; def lookup(name); public_send(name); end; end"
}
raise unless FormFlow.derive(sample).first.map { _1[:type] }==["::Symbol","::Symbol","(::Symbol | ::request_value)"]
raise unless FormFlow.derive(sample.merge("other.rb"=>"record.lookup(1)")).empty?
[["f.area :text","f.area field"],["record.lookup","name=1; record.lookup"],["params[:field]","params[key]"],["form_with","custom_form"],["@object, method","method, @object"]].each do |a,b|
  raise a unless FormFlow.derive(sample.transform_values { _1.sub(a,b) }).empty?
end
puts "form flow tests OK"
