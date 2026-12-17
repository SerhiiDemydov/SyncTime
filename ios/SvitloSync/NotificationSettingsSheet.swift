import SwiftUI
import UIKit

struct NotificationSettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var viewModel: ScheduleViewModel

    var body: some View {
        ZStack {
            DesignTokens.bgPowerOff.ignoresSafeArea()

            VStack(spacing: 16) {
                HStack {
                    Text("Сповіщення")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(DesignTokens.cardDark)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                            .frame(width: 40, height: 40)
                            .background(DesignTokens.whiteSurface, in: Circle())
                    }
                    .accessibilityLabel("Закрити")
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)

                VStack(spacing: 0) {
                    Toggle(
                        isOn: Binding(
                            get: { viewModel.notifyBeforeStart },
                            set: { newVal in
                                Task { await viewModel.setNotifyBeforeStart(newVal) }
                            }
                        )
                    ) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("За 10 хв до появи")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(DesignTokens.cardDark)
                            Text("Нагадати перед початком спільного світла")
                                .font(.system(size: 13))
                                .foregroundStyle(DesignTokens.mutedTextOnLight)
                        }
                    }
                    .tint(DesignTokens.yellowScale)
                    .padding(16)

                    Divider().padding(.leading, 16)

                    Toggle(
                        isOn: Binding(
                            get: { viewModel.notifyBeforeEnd },
                            set: { newVal in
                                Task { await viewModel.setNotifyBeforeEnd(newVal) }
                            }
                        )
                    ) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("За 15 хв до вимкнення")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(DesignTokens.cardDark)
                            Text("Попередити перед завершенням спільного вікна")
                                .font(.system(size: 13))
                                .foregroundStyle(DesignTokens.mutedTextOnLight)
                        }
                    }
                    .tint(DesignTokens.yellowScale)
                    .padding(16)
                }
                .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .padding(.horizontal, 16)

                if viewModel.notificationStatus == .denied {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Дозвіл на сповіщення вимкнено в системі")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(DesignTokens.cardDark)
                        Text("Щоб отримувати нагадування на iPhone, увімкніть сповіщення для SvitloSync у Параметрах.")
                            .font(.system(size: 13))
                            .foregroundStyle(DesignTokens.mutedTextOnLight)

                        Button {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            Text("Відкрити Параметри")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(DesignTokens.cardDark, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(DesignTokens.whiteSurface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                    .padding(.horizontal, 16)
                }

                Spacer()
            }
        }
        .presentationDetents([.medium])
        .presentationCornerRadius(DesignTokens.radiusSheet)
        .task {
            await viewModel.refreshNotificationStatus()
        }
    }
}
