# frozen_string_literal: true

module ParallexCms
  module Posts
    module Admin
      # The ideas inbox: things worth writing about, waiting for a quiet moment.
      class IdeasController < ApplicationController
        before_action :set_idea, only: %i[update destroy draft]

        def index
          @ideas = Idea.where.not(status: "dismissed").order(Arel.sql("status = 'new' DESC"), created_at: :desc)
          @ai_ready = AiClient.available?
        end

        def create
          idea = Idea.new(idea_params)
          if idea.save
            redirect_to admin_ideas_path, notice: "Saved. It will wait here until you are ready."
          else
            redirect_to admin_ideas_path, alert: idea.errors.full_messages.to_sentence
          end
        end

        def update
          status = params.dig(:idea, :status).to_s
          if Idea::STATUSES.include?(status) && @idea.update(status: status)
            redirect_to admin_ideas_path, notice: "Updated."
          else
            redirect_to admin_ideas_path, alert: "That did not work."
          end
        end

        def destroy
          @idea.destroy
          redirect_to admin_ideas_path, notice: "Removed."
        end

        # Asks the writing helper for a first draft. Never publishes.
        def draft
          post = AiDrafter.new.draft_from(@idea)
          redirect_to edit_admin_post_path(post.slug), notice: "A first draft is ready. Read it and make it yours before you publish."
        rescue AiClient::Error => e
          redirect_to admin_ideas_path, alert: e.message
        end

        def suggest
          made = AiDrafter.new.suggest_ideas
          redirect_to admin_ideas_path, notice: made.empty? ? "No new ideas this time." : "Added #{made.size} #{'idea'.pluralize(made.size)}."
        rescue AiClient::Error => e
          redirect_to admin_ideas_path, alert: e.message
        end

        private

        def set_idea
          @idea = Idea.find(params[:id])
        end

        def idea_params
          params.require(:idea).permit(:title, :notes)
        end
      end
    end
  end
end
