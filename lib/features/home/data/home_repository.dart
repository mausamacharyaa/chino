import 'backend_health.dart';
import 'home_api_service.dart';

abstract interface class HomeRepository {
  Future<BackendHealth> getHealth();
}

class ApiHomeRepository implements HomeRepository {
  const ApiHomeRepository(this._apiService);

  final HomeApiService _apiService;

  @override
  Future<BackendHealth> getHealth() => _apiService.getHealth();
}
