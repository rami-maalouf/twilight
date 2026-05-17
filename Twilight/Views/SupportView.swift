import SwiftUI
import TelemetryDeck

// let THREADS_URL = "https://www.threads.com/@psycho.baller"
let TWITTER_URL = "https://x.com/rami__maalouf"
let INSTAGRAM_URL = "https://www.instagram.com/psycho.baller"
let LINKEDIN_URL = "https://www.linkedin.com/in/rami-m"
let GITHUB_URL = "https://github.com/ramimaalouf"
let YOUTUBE_URL = "https://www.youtube.com/@psycho.baller"
let DONATE_URL = "https://ko-fi.com/ramimaalouf"

struct SupportView: View {
  @EnvironmentObject var donationManager: TipManager
  @EnvironmentObject var themeManager: ThemeManager
  @Environment(\.colorScheme) private var colorScheme

  var theme: AppTheme {
      ThemeManager.shared.currentTheme(for: colorScheme)
  }

  @State private var stampScale: CGFloat = 0.1
  @State private var stampRotation: Double = 0
  @State private var stampOpacity: Double = 0.0

  var body: some View {
    // Thank you stamp image and header
    VStack(alignment: .center, spacing: 30) {
      Spacer()

      Image("ThankYouStamp")
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(width: 300, height: 300)
        .scaleEffect(stampScale)
        .rotationEffect(.degrees(stampRotation))
        .opacity(stampOpacity)
        .onAppear {
          withAnimation(.spring(response: 0.4, dampingFraction: 0.6, blendDuration: 0)) {
            stampScale = 1
            stampRotation = 8
            stampOpacity = 1
          }
        }
        .padding(.bottom, 20)

      Text(
        "Thank you for your support! I created Twilight because I believe everyone deserves better sleep. Your support, whether through reviews, shares, or donations helps keep this app free and accessible to everyone seeking healthier sleep habits."
      )
      .font(.body)
      .multilineTextAlignment(.center)
      .foregroundColor(.secondary)
      .fadeInSlide(delay: 0.3)

      Text(
        "Questions? Reach out to me."
      )
      .font(.body)
      .multilineTextAlignment(.center)
      .foregroundColor(.secondary)
      .fadeInSlide(delay: 0.4)

      HStack(alignment: .center, spacing: 20) {
        Link(destination: URL(string: LINKEDIN_URL)!) {
          Image("LinkedIn")
            .renderingMode(.template)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 34, height: 34)
            .foregroundColor(theme.textPrimary)
        }
        .simultaneousGesture(TapGesture().onEnded {
            Analytics.track("Support.Social.LinkedIn.Tapped")
        })
        Link(destination: URL(string: INSTAGRAM_URL)!) {
          Image("Instagram")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 30, height: 30)
        }
        .simultaneousGesture(TapGesture().onEnded {
            Analytics.track("Support.Social.Instagram.Tapped")
        })
        Link(destination: URL(string: YOUTUBE_URL)!) {
          Image("YouTube")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 30, height: 30)
        }
        .simultaneousGesture(TapGesture().onEnded {
            Analytics.track("Support.Social.YouTube.Tapped")
        })
        Link(destination: URL(string: TWITTER_URL)!) {
          Image("Twitter")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 30, height: 30)
        }
        .simultaneousGesture(TapGesture().onEnded {
            Analytics.track("Support.Social.Twitter.Tapped")
        })
        Link(destination: URL(string: GITHUB_URL)!) {
          Image("GitHub")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: 30, height: 30)
        }
        .simultaneousGesture(TapGesture().onEnded {
            Analytics.track("Support.Social.GitHub.Tapped")
        })
      }
      .fadeInSlide(delay: 0.5)

      Spacer()

      ActionButton(
        title: donationButtonTitle,
        backgroundColor: donationManager.hasPurchasedTip ? .gray : themeManager.themeColor,
        iconName: "heart.fill",
        iconColor: donationManager.hasPurchasedTip ? .red : nil,
        isLoading: donationManager.loadingTip || donationManager.loadingProducts,
        isDisabled: donationManager.hasPurchasedTip,
        action: {
          if !donationManager.hasPurchasedTip {
            Analytics.track("Support.Donate.Tapped")
            donationManager.tip()
          }
        }
      )
      .fadeInSlide(delay: 0.6)

      if !donationManager.hasPurchasedTip {
        Button {
          Analytics.track("Support.Donate.RestoreTapped")
          donationManager.restorePurchases()
        } label: {
          Text("Restore Donation")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(themeManager.themeColor)
        }
        .disabled(donationManager.loadingTip || donationManager.loadingProducts)
        .fadeInSlide(delay: 0.7)
      }
    }
    .padding(.horizontal, 20)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(theme.backgroundGradient.ignoresSafeArea())
    .onAppear {
        Analytics.track("Support.Viewed")
    }
    .alert(
      "Donation",
      isPresented: Binding(
        get: { donationManager.purchaseError != nil },
        set: { newValue in
          if !newValue {
            donationManager.purchaseError = nil
          }
        }
      )
    ) {
      Button("OK", role: .cancel) {}
    } message: {
      Text(donationManager.purchaseError ?? "Please try again later.")
    }
  }

  private var donationButtonTitle: String {
    if donationManager.hasPurchasedTip {
      return "Thank you for the donation"
    }

    if donationManager.loadingProducts {
      return "Loading Donation..."
    }

    return "Donate"
  }
}

#Preview {
  NavigationStack {
    SupportView()
      .environmentObject(TipManager())
  }
}
