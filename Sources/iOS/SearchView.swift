import SwiftUI

// 検索閲覧画面
struct SearchView: View {
    @StateObject private var viewModel = SearchViewModel(settings: AppSettings.loadFromUserDefaults())
    @State private var hasLoaded = false
    // 作成したファイルのパス。作成フォームが閉じてから編集画面で開く
    @State private var createdFilePath: String?
    // ディープリンクで開くファイルのパス。開いたら nil に戻す
    @Binding var deepLinkPath: String?

    init(deepLinkPath: Binding<String?> = .constant(nil)) {
        _deepLinkPath = deepLinkPath
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // コンテンツエリア
            ZStack {
                // 検索結果表示
                if viewModel.showingResults {
                    resultListView
                        .dismissKeyboardOnTap()
                }

                // 初期状態（emptystate）
                if !viewModel.showingResults {
                    emptyStateView
                        .dismissKeyboardOnTap()
                }

                // 読み込み中
                if viewModel.isSearching {
                    loadingView
                }
            }

            // 検索フォーム（ボトムナビの上に固定）
            searchFormView
        }
        .onAppear {
            guard !hasLoaded else { return }
            hasLoaded = true
            if deepLinkPath == nil {
                // 初期表示時にルートディレクトリの内容を表示
                viewModel.search()
            }
            openDeepLinkIfNeeded()
        }
        .onChange(of: deepLinkPath) { _, _ in
            openDeepLinkIfNeeded()
        }
        .sheet(item: $viewModel.editingFile) { file in
            EditView(
                viewModel: EditViewModel(
                    settings: AppSettings.loadFromUserDefaults(),
                    initialContent: ""
                ),
                filePath: file.path,
                onSave: {
                    viewModel.editingFile = nil
                }
            )
        }
        .sheet(isPresented: $viewModel.showingNewFileForm, onDismiss: openCreatedFileIfNeeded) {
            newFileFormView
        }
    }
    
    private func openDeepLinkIfNeeded() {
        guard let path = deepLinkPath else { return }
        deepLinkPath = nil
        viewModel.openFileByPath(path)
    }

    // 作成したファイルは、作成フォームのシートが閉じてから編集画面のシートで開く
    private func openCreatedFileIfNeeded() {
        guard let path = createdFilePath else { return }
        createdFilePath = nil
        viewModel.openFileByPath(path)
    }

    // 検索フォーム
    private var searchFormView: some View {
        VStack(spacing: 0) {
            Divider()
            
            HStack {
                TextField("検索", text: $viewModel.searchQuery)
                    .padding(8)
                    .background(Color(.systemGray6))
                    .cornerRadius(8)
                
                Button(action: {
                    viewModel.search()
                }) {
                    Text("検索")
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(Color(UIColor.systemBackground))
        }
    }
    
    // 初期状態（emptystate）
    private var emptyStateView: some View {
        VStack {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 50))
                .foregroundColor(.gray)
                .padding()
            
            Text("検索してファイルを表示")
                .font(.headline)
                .foregroundColor(.gray)
            
            Text("検索フォームにキーワードを入力して検索ボタンを押してください")
                .font(.subheadline)
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding()
        }
    }
    
    // 検索結果リスト
    private var resultListView: some View {
        List {
            if !viewModel.currentPath.isEmpty {
                // 親ディレクトリに戻るボタン
                Button(action: {
                    viewModel.navigateToParentDirectory()
                }) {
                    HStack {
                        Image(systemName: "arrow.up.doc")
                            .foregroundColor(.blue)
                        
                        Text("上の階層へ")
                            .foregroundColor(.primary)
                        
                        Spacer()
                    }
                    .padding(.vertical, 4)
                }
            }
            
            // 新規ファイル作成ボタン
            Button(action: {
                viewModel.showNewFileForm()
            }) {
                HStack {
                    Image(systemName: "doc.badge.plus")
                        .foregroundColor(.green)
                    
                    Text("新規ファイル作成")
                        .foregroundColor(.primary)
                    
                    Spacer()
                }
                .padding(.vertical, 4)
            }
            
            if let errorMessage = viewModel.errorMessage {
                Text(errorMessage)
                    .foregroundColor(.red)
                    .padding()
            } else if viewModel.searchResults.isEmpty {
                Text("検索結果がありません")
                    .foregroundColor(.gray)
                    .padding()
            } else {
                ForEach(viewModel.searchResults) { result in
                    Button(action: {
                        if result.type == .directory {
                            viewModel.selectFile(result)
                        } else {
                            // ファイルの場合はEditViewを表示
                            viewModel.editingFile = result
                        }
                    }) {
                        HStack {
                            Image(systemName: result.type == .directory ? "folder" : "doc.text")
                                .foregroundColor(result.type == .directory ? .blue : .gray)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(result.name)
                                    .foregroundColor(.primary)

                                // 検索クエリが入力されている場合のみパスを表示
                                if !viewModel.searchQuery.isEmpty {
                                    Text(result.path)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                            }

                            Spacer()

                            if result.type == .directory {
                                Image(systemName: "chevron.right")
                                    .foregroundColor(.gray)
                                    .font(.caption)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .contextMenu {
                        if result.type == .file {
                            CopyPathMenu(path: result.path)
                        }
                    }
                }
            }
        }
        .listStyle(PlainListStyle())
    }
    
    // 読み込み中表示
    private var loadingView: some View {
        VStack {
            ProgressView("読み込み中...")
                .padding()
            Text("GitHub からデータを取得しています")
                .font(.caption)
                .foregroundColor(.green)
        }
        .padding()
        .background(Color.green.opacity(0.1))
        .cornerRadius(8)
    }
    
    // 新規ファイル作成フォーム
    private var newFileFormView: some View {
        NavigationView {
            VStack(spacing: 20) {
                Text("新規ファイル作成")
                    .font(.headline)
                    .padding(.top)
                
                VStack(alignment: .leading, spacing: 8) {
                    Text("ファイルパス")
                        .font(.subheadline)
                        .foregroundColor(.gray)
                    
                    TextField("ファイルパス", text: $viewModel.newFileName)
                        .padding()
                        .background(Color(.systemGray6))
                        .cornerRadius(8)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    
                    Text("※ .md拡張子は自動的に追加されます")
                        .font(.caption)
                        .foregroundColor(.gray)
                    
                    Text("※ パスが / で終わる場合は index.md が追加されます")
                        .font(.caption)
                        .foregroundColor(.gray)
                }
                .padding(.horizontal)
                
                if viewModel.isCreatingFile {
                    ProgressView("ファイル作成中...")
                        .padding()
                }
                
                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .padding()
                }
                
                Spacer()
            }
            .navigationBarItems(
                leading: Button("キャンセル") {
                    viewModel.cancelNewFileForm()
                },
                trailing: Button("作成") {
                    viewModel.createNewFile { success, filePath in
                        if success, let filePath = filePath {
                            createdFilePath = filePath
                        }
                    }
                }
                .disabled(viewModel.newFileName.isEmpty || viewModel.isCreatingFile)
            )
            .dismissKeyboardOnTap()
        }
    }
}

#Preview {
    SearchView()
}