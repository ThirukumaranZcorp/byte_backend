require "csv"
class Api::V1::TransactionsController < ApplicationController
  before_action :authorize_request

    TRANSACTIONS_PER_PAGE = 12

    def create_next_page
      unless @current_user&.role == 1
        return render json: {
          error: "Access denied"
        }, status: :forbidden
      end

      user = User.where.not(role: 1).find_by(id: params[:id])

      unless user
        return render json: {
          error: "User not found"
        }, status: :not_found
      end

      page = params[:page].to_s

      unless page.match?(/\A[1-9]\d{0,5}\z/) && page.to_i >= 2
        return render json: {
          error: "Invalid page number"
        }, status: :unprocessable_entity
      end

      page = page.to_i

      result = user.with_lock do
        transactions = user.transactions

        highest_month = transactions.maximum(:month_count).to_i

        total_pages = [
          (highest_month.to_f / TRANSACTIONS_PER_PAGE).ceil,
          1
        ].max

        if page <= total_pages
          {
            status: :ok,
            message: "Page already available"
          }
        elsif page != total_pages + 1
          {
            status: :unprocessable_entity,
            error: "Pages must be created in sequence"
          }
        else
          previous_start = (page - 2) * TRANSACTIONS_PER_PAGE + 1
          previous_end = (page - 1) * TRANSACTIONS_PER_PAGE

          previous_months = (previous_start..previous_end).to_a

          paid_months = transactions
            .where(month_count: previous_months)
            .where(status: "PAID")
            .distinct
            .pluck(:month_count)

          if (previous_months - paid_months).any?
            {
              status: :unprocessable_entity,
              error: "Complete all 12 months before opening the next page"
            }
          else
            first_month = previous_end + 1
            last_month = previous_end + TRANSACTIONS_PER_PAGE

            (first_month..last_month).each do |month|
              transactions.find_or_create_by!(
                month_count: month
              )
            end

            {
              status: :created,
              message: "Next transaction page created successfully"
            }
          end
        end
      end

      status = result.delete(:status)

      if [:ok, :created].include?(status)
        result[:transactions] = user.transactions
          .order(:month_count, :id)
          .as_json

        result[:page] = page

        result[:total_pages] = [
          (user.transactions.maximum(:month_count).to_i.to_f /
            TRANSACTIONS_PER_PAGE).ceil,
          1
        ].max
      end

      render json: result, status: status
    end

    def show
      user = User.find_by(id: params[:id])

      unless user
        return render json: {
          error: "User not found"
        }, status: :not_found
      end

      unless @current_user &&
             (@current_user.role == 1 || @current_user.id == user.id)
        return render json: {
          error: "Access denied"
        }, status: :forbidden
      end

      render json: user.transactions.order(:month_count, :id)
    end


#   def upload
#     file = params[:file]
#     return render json: { error: "No file uploaded" }, status: :bad_request unless file

#     CSV.foreach(file.path, headers: true) do |row|
#       current_user.transactions.create!(
#         month: row["Month"],
#         confirmation_number: row["Confirmation"],
#         transaction_date: row["Date & Time"],
#         from_account: row["From Account"],
#         to_account: row["To Account"],
#         bank: row["Bank"],
#         amount: row["Amount"],
#         fee: row["Fee"],
#         total: row["Total"],
#         service: row["Service"],
#         ref_number: row["Ref"],
#         notes: row["Notes"],
#         status: row["Status"],
#         remarks: row["Remarks"],
#         currency: row["Currency"],
#         user_id: params[:id]
#       )
#     end

#     render json: { message: "File uploaded successfully!" }
#   end


    require "roo"

    def upload
      unless @current_user&.role == 1
        return render json: {
          error: "Access denied"
        }, status: :forbidden
      end

    file = params[:file]
    return render json: { error: "No file uploaded" }, status: :bad_request unless file

    user = User.find_by(id: params[:id])
    return render json: { error: "User not found" }, status: :not_found unless user

    spreadsheet =
        case File.extname(file.original_filename)
        when ".csv"  then Roo::CSV.new(file.path)
        when ".xls"  then Roo::Excel.new(file.path)
        when ".xlsx" then Roo::Excelx.new(file.path)
        else
        return render json: { error: "Unsupported file format" }, status: :unprocessable_entity
        end

    header_row_index = 1
    header = spreadsheet.row(header_row_index).compact
    puts "🔹 Header Row: #{header.inspect}"

    user.with_lock do
      ((header_row_index + 1)..spreadsheet.last_row).each do |i|
          row_data = spreadsheet.row(i)
          row = Hash[[header, row_data].transpose]
          next if row.values.all?(&:blank?)

          # Identify month_count (make sure it's numeric)
          month_count = row["Month"].to_i
          next if month_count.zero?

          # Find existing transaction for same user & month_count
          existing = user.transactions.find_by(month_count: month_count)

          transaction_data = {
          month: row["Date"],
          confirmation_number: row["Confirmation Number"],
          to_account: row["Destination Account"],
          bank: row["Wallet Address/Bank Name"],
          amount: row["Amount"],
          fee: row["Transfer Fee"],
          total: row["Total Amount"],
          service: row["Transfer Medium"],
          status: row["Status"],
          month_count: month_count,
          airdrop_amount: row["Airdrop Amount"], # Manual from file
          profit_amount: row["Profit Amount"],
          currency: row["Currency"]
          }

          if existing
          # Update old record
          existing.update!(transaction_data)
          puts "🟡 Updated existing record for Month #{month_count}"
          else
          # Create new record
          user.transactions.create!(transaction_data)
          puts "🟢 Created new record for Month #{month_count}"
          end
      end
    end

    render json: { message: "File uploaded successfully for user ##{user.id}!" }

    rescue => e
    render json: { error: "Failed to process file: #{e.message}" }, status: :internal_server_error
    end




    # def upload
    # file = params[:file]
    # return render json: { error: "No file uploaded" }, status: :bad_request unless file

    # # Find the user passed in the URL (e.g., /upload_transactions/14)
    # user = User.find_by(id: params[:id])
    # return render json: { error: "User not found" }, status: :not_found unless user

    # CSV.foreach(file.path, headers: true) do |row|
    #     user.transactions.create!(
    #     month: row["Month"],
    #     confirmation_number: row["Confirmation"],
    #     transaction_date: row["Date & Time"],
    #     from_account: row["From Account"],
    #     to_account: row["To Account"],
    #     bank: row["Bank"],
    #     amount: row["Amount"],
    #     fee: row["Fee"],
    #     total: row["Total"],
    #     service: row["Service"],
    #     ref_number: row["Ref"],
    #     notes: row["Notes"],
    #     status: row["Status"],
    #     remarks: row["Remarks"],
    #     currency: row["Currency"]
    #     )
    # end

    # render json: { message: "File uploaded successfully for user ##{user.id}!" }
    # end

end


