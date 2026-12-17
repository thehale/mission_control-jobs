require "test_helper"

class MissionControl::Jobs::JobsControllerTest < ActionDispatch::IntegrationTest
  test "retry job with invalid ID" do
    post mission_control_jobs.application_job_retry_url(@application, "unknown_id")
    assert_redirected_to mission_control_jobs.application_jobs_url(@application, :failed)
    follow_redirect!

    assert_select "article.is-danger", /Job with id 'unknown_id' not found/
  end

  test "retry jobs when there are multiple instances of the same job due to automatic retries" do
    job = AutoRetryingJob.perform_later

    perform_enqueued_jobs_async

    get mission_control_jobs.application_jobs_url(@application, :failed)
    assert_response :ok

    assert_select "tr.job", 1
    assert_select "tr.job", /AutoRetryingJob\s+Enqueued less than 5 seconds ago\s+AutoRetryingJob::RandomError/

    post mission_control_jobs.application_job_retry_url(@application, job.job_id)
    assert_redirected_to mission_control_jobs.application_jobs_url(@application, :failed)
    follow_redirect!

    assert_select "article.is-danger", text: /Job with id '#{job.job_id}' not found/, count: 0
    assert_select "tr.job", 0
  end

  test "retry a job from an API client" do
    FailingJob.perform_later
    perform_enqueued_jobs_async
    job = ActiveJob.jobs.failed.sole

    with_forgery_protection do
      headers = { "X-CSRF-Token" => read_authenticity_token }

      post mission_control_jobs.application_job_retry_url(@application, job.job_id), as: :json, headers: headers
      assert_response :no_content
      assert_empty ActiveJob.jobs.failed

      post mission_control_jobs.application_job_retry_url(@application, job.job_id), as: :json, headers: headers
      assert_response :not_found
      assert_equal "Job with id '#{job.job_id}' not found", response.parsed_body["error"]
    end
  end

  test "retry a job from an API client that accepts any format" do
    FailingJob.perform_later
    perform_enqueued_jobs_async
    job = ActiveJob.jobs.failed.sole

    with_forgery_protection do
      post mission_control_jobs.application_job_retry_url(@application, job.job_id), params: "{}",
        headers: { "Content-Type" => "application/json", "Accept" => "*/*", "X-CSRF-Token" => read_authenticity_token }
    end

    assert_response :no_content
    assert_empty ActiveJob.jobs.failed
  end

  test "retry a job on an unknown server from an API client" do
    with_forgery_protection do
      post mission_control_jobs.application_job_retry_url(@application, "some_id", server_id: "unknown"), as: :json,
        headers: { "X-CSRF-Token" => read_authenticity_token }
    end

    assert_response :not_found
    assert_equal "Server not found", response.parsed_body["error"]
  end

  test "retry a job from another site" do
    FailingJob.perform_later
    perform_enqueued_jobs_async
    job = ActiveJob.jobs.failed.sole

    with_forgery_protection do
      get mission_control_jobs.application_jobs_url(@application, :failed)

      assert_raises ActionController::InvalidAuthenticityToken do
        post mission_control_jobs.application_job_retry_url(@application, job.job_id)
      end

      assert_raises ActionController::InvalidAuthenticityToken do
        post mission_control_jobs.application_job_retry_url(@application, job.job_id), as: :json
      end
    end

    assert_equal 1, ActiveJob.jobs.failed.count
  end

  private
    def with_forgery_protection
      previous_allow_forgery_protection, ActionController::Base.allow_forgery_protection = ActionController::Base.allow_forgery_protection, true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = previous_allow_forgery_protection
    end

    def read_authenticity_token
      get mission_control_jobs.application_jobs_url(@application, :failed)
      css_select("meta[name=csrf-token]").sole["content"]
    end
end
