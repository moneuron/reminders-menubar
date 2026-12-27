import SwiftUI

struct NoFilterSelectedView: View {
    var body: some View {
        VStack(spacing: 4) {
            Image(rmbSymbol: .filterCircle)
                .font(.title)

            Text("No reminders to show")
                .font(.headline)
                .multilineTextAlignment(.center)
            
            Text("Change the reminders filter options")
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.bottom, 36)
        .padding(.horizontal, 12)
    }
}

#Preview {
    NoFilterSelectedView()
}
