import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../core/di/injection.dart';
import '../core/theme/app_theme.dart';
import '../core/widgets/bhojan_connectivity_banner.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_event.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/cart/presentation/bloc/cart_bloc.dart';
import '../features/orders/domain/repositories/orders_repository.dart';
import '../features/orders/presentation/bloc/orders_bloc.dart';
import '../features/orders/presentation/bloc/orders_event.dart';
import '../features/assistant/presentation/bloc/voice_assistant_bloc.dart';
import '../features/assistant/presentation/widgets/ambient_voice_overlay.dart';
import 'routes/app_router.dart';

class OrderBhojanApp extends StatelessWidget {
  const OrderBhojanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>(
          create: (context) => AuthBloc(
            authRepository: sl<AuthRepository>(),
          )..add(const AuthCheckRequested()),
        ),
        BlocProvider<CartBloc>.value(
          value: sl<CartBloc>(),
        ),
        BlocProvider<OrdersBloc>(
          create: (context) => OrdersBloc(
            ordersRepository: sl<OrdersRepository>(),
          )..add(const OrdersLoadRequested()),
        ),
        BlocProvider<VoiceAssistantBloc>(
          create: (context) => VoiceAssistantBloc(
            directCartBloc: context.read<CartBloc>(),
          ),
        ),
      ],
      child: MaterialApp.router(
        title: 'OrderBhojan',
        debugShowCheckedModeBanner: false,
        theme: BhojanTheme.lightTheme,
        routerConfig: BhojanRouter.router,
        builder: (context, child) {
          return BlocListener<AuthBloc, AuthState>(
            listenWhen: (previous, current) =>
                previous is! AuthInitial &&
                previous is! AuthLoading &&
                previous.runtimeType != current.runtimeType &&
                (current is Authenticated || current is Unauthenticated),
            listener: (context, authState) {
              context.read<OrdersBloc>().add(const OrdersLoadRequested());
            },
            child: BhojanConnectivityBanner(
              child: AmbientVoiceOverlay(
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          );
        },
      ),
    );
  }
}
