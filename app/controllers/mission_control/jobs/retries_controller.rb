class MissionControl::Jobs::RetriesController < MissionControl::Jobs::ApplicationController
  include MissionControl::Jobs::JobScoped

  def create
    @job.retry

    respond_to do |format|
      format.json { head :no_content }
      format.any { redirect_to application_jobs_url(@application, :failed, **jobs_filter_param), notice: "Retried job with id #{@job.job_id}" }
    end
  end

  private
    def jobs_relation
      ActiveJob.jobs.failed
    end
end
