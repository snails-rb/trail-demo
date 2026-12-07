# Shared form base for the query forms: the API error names the parameter
# with the spelling the client sent, not the humanized field label.
class ApplicationForm < Snails::Form
  def human_attribute_name(attribute)
    attribute.to_s
  end
end
