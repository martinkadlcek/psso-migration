//
//  LanguageSelector.swift
//  pSSO Migration
//

import SwiftUI

struct LanguageSelector: View {
    @Binding var selectedLanguage: String
    var onLanguageChange: (() -> Void)?
    
    var body: some View {
        HStack(spacing: 0) {
            Button(action: {
                changeLanguage(to: "en")
            }) {
                Text(localizedString("language_english", language: selectedLanguage))
                    .font(.system(size: 13))
                    .foregroundColor(selectedLanguage == "en" ? .white : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(width: 100)
                    .background(selectedLanguage == "en" ? Color.brandAccent : Color.clear)
            }
            .buttonStyle(PlainButtonStyle())
            
            Button(action: {
                changeLanguage(to: "cs")
            }) {
                Text(localizedString("language_czech", language: selectedLanguage))
                    .font(.system(size: 13))
                    .foregroundColor(selectedLanguage == "cs" ? .white : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .frame(width: 100)
                    .background(selectedLanguage == "cs" ? Color.brandAccent : Color.clear)
            }
            .buttonStyle(PlainButtonStyle())
        }
        .background(Color(NSColor.controlBackgroundColor))
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color(NSColor.separatorColor), lineWidth: 1)
        )
    }
    
    private func changeLanguage(to lang: String) {
        selectedLanguage = lang
        AppLanguage.current = lang
        
        // Notify parent view to refresh
        onLanguageChange?()
    }
}
