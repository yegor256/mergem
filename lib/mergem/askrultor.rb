# SPDX-FileCopyrightText: Copyright (c) 2022-2026 Yegor Bugayenko
# SPDX-License-Identifier: MIT

# Ask Rultor to merge a pull request.
# Author:: Yegor Bugayenko (yegor256@gmail.com)
# Copyright:: Copyright (c) 2022-2026 Yegor Bugayenko
# License:: MIT
class Mergem::AskRultor
  def initialize(api, loog)
    @api = api
    @loog = loog
    @bots = ['renovate[bot]', 'dependabot[bot]', 'dependabot-preview[bot]']
  end

  def ask(repo, num)
    begin
      user = @api.user[:login]
    rescue Octokit::Unauthorized
      user = 'yegor256'
      @loog.debug('You are not using GitHub token :( Try to use --token option.')
    end
    title = "#{repo}##{num}"
    author = @api.issue(repo, num)[:user][:login]
    unless @bots.include?(author)
      @loog.debug("#{title} is authored by @#{author} (not a bot)")
      return true
    end
    json = @api.issue_comments(repo, num)
    @loog.debug("Found #{json.count} comments in #{title}")
    unless json.find { |j| j[:user][:login] == user }.nil?
      @loog.debug("#{title} was already discussed by @#{user}")
      return true
    end
    sha = @api.pull_request(repo, num)[:head][:sha]
    unless successful?(repo, sha)
      @loog.debug("Commit status at #{title} is not successful, let's try to merge later")
      return false
    end
    checks = @api.check_runs_for_ref(repo, sha)[:check_runs]
    checks.each do |check|
      if check[:status] != 'completed'
        @loog.debug("Check #{check[:id]} at #{title} is still running, let's try to merge later")
        return false
      end
      if check[:conclusion] != 'success'
        @loog.debug("Check #{check[:id]} at #{title} failed, let's try to merge later")
        return false
      end
      @loog.debug("Check #{check[:id]} at #{title} is '#{check[:status]}/#{check[:conclusion]}', good!")
    end
    @loog.debug("All #{checks.count} check(s) completed successfully in #{title}")
    msg = '@rultor please, try to merge'
    msg += ", since #{checks.count} checks have passed" if checks.any?
    @api.create_pull_request_review(repo, num, { event: 'APPROVE' })
    @api.add_comment(repo, num, msg)
    @loog.info("Comment added to #{title}")
    true
  end

  private

  def successful?(repo, sha)
    status = @api.combined_status(repo, sha)
    status[:statuses].empty? || status[:state] == 'success'
  end
end
