require_relative "format_probe"
class ProbeController
  def inline_template
    render inline: "<%= 1 + 2 %>"
  end
  def nested_failure
    respond_to do |format|
      format.json { handled_failure }
    end
  end
  def handled_failure
    respond_to do |format|
      format.html { head :unprocessable_entity }
      format.json { render json: {errors:[]} }
    end
  end
end
values=[run(:inline_template,:html,nil),run(:nested_failure,:json,nil),run(:handled_failure,:html,nil)]
p values.map(&:class)
raise unless values==["3",'{"errors":[]}',true]
