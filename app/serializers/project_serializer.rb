# JSON for a project (spec projects), for viewer, with the number of its
# open changes missing a clone (spec projects, "Changes missing a clone";
# agents-can-switch-between-changes design.md, decision 10).
class ProjectSerializer
  # Each project's JSON, for viewer, with the changes missing a clone counted
  # for all of them in one grouped query.
  def self.list(projects, viewer:)
    projects = projects.to_a
    counts = Change.missing_clone.where(project_id: projects.map(&:id)).group(:project_id).count
    projects.map { |project| new(project, viewer:, changes_missing_clone: counts.fetch(project.id, 0)) }
  end

  # changes_missing_clone: the count, where the caller counted it.
  def initialize(project, viewer:, changes_missing_clone: nil)
    @project = project
    @viewer = viewer
    @changes_missing_clone = changes_missing_clone
  end

  def as_json(*)
    {
      id: @project.id,
      title: @project.title,
      short_name: @project.short_name,
      owner_id: @project.owner_id,
      owned_by_me: @project.owned_by?(@viewer),
      changes_missing_clone: @changes_missing_clone || Change.missing_clone.where(project_id: @project.id).count
    }
  end
end
