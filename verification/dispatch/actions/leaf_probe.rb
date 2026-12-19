class Article; end
class Divider; end
Entry = Struct.new(:target) do
  def article
    target if target.is_a?(Article)
  end
end
def insert(target)
  row = Entry.new(target)
  yield row if block_given?
  row
end
page = Article.new
entry = insert(page)
raise unless entry.article.equal?(page)
entry.target = Divider.new
raise unless entry.article.nil?
changed = insert(page) { |row| row.target = Divider.new }
raise unless changed.article.nil?
raise unless insert(Divider.new).article.nil?
