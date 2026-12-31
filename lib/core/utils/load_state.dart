enum LoadStatus { idle, loading, loaded, failed }

class LoadState {
  const LoadState._(this.status, [this.errorMessage]);

  const LoadState.idle() : this._(LoadStatus.idle);
  const LoadState.loading() : this._(LoadStatus.loading);
  const LoadState.loaded() : this._(LoadStatus.loaded);
  const LoadState.failed(String message) : this._(LoadStatus.failed, message);

  final LoadStatus status;
  final String? errorMessage;

  bool get isIdle => status == LoadStatus.idle;
  bool get isLoading => status == LoadStatus.loading;
  bool get isLoaded => status == LoadStatus.loaded;
  bool get isFailed => status == LoadStatus.failed;
}
