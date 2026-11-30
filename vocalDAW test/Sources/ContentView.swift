import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @StateObject private var studio = VocalStudioEngine()
    @State private var showFileImporter = false
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                // Блок импорта бита
                VStack(spacing: 12) {
                    Text(studio.beatName)
                        .font(.headline)
                        .lineLimit(1)
                    
                    Button(action: { showFileImporter = true }) {
                        Label("Импортировать бит (MP3 / WAV)", systemImage: "folder.badge.plus")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue.opacity(0.15))
                            .cornerRadius(12)
                    }
                    
                    HStack {
                        Image(systemName: "speaker.wave.1")
                        Slider(value: $studio.beatVolume, in: 0...1)
                        Image(systemName: "speaker.wave.3")
                    }
                    .padding(.horizontal, 4)
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .cornerRadius(16)
                
                // Блок выбора пресета сведения
                VStack(alignment: .leading, spacing: 12) {
                    Text("Пресет сведения вокала")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    Picker("Пресет", selection: $studio.selectedPreset) {
                        ForEach(VocalPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    Toggle("Мониторинг в наушниках", isOn: $studio.monitoringEnabled)
                        .padding(.top, 4)
                }
                .padding()
                .background(Color(.secondarySystemBackground))
                .cornerRadius(16)
                
                Spacer()
                
                // Кнопки управления записью и прослушиванием
                HStack(spacing: 20) {
                    Button(action: { studio.toggleRecording() }) {
                        VStack {
                            Image(systemName: studio.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                                .font(.system(size: 56))
                            Text(studio.isRecording ? "Стоп" : "Запись")
                                .font(.caption)
                        }
                        .foregroundColor(.red)
                    }
                    
                    if studio.hasRecording {
                        Button(action: { studio.togglePlayback() }) {
                            VStack {
                                Image(systemName: studio.isPlaying ? "stop.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 56))
                                Text(studio.isPlaying ? "Стоп" : "Слушать")
                                    .font(.caption)
                            }
                            .foregroundColor(.green)
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .padding()
            .navigationTitle("VocalDAW")
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    studio.importBeat(url: url)
                }
            }
        }
    }
}
