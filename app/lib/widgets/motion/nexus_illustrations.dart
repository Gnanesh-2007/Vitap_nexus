import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

enum NexusIllo {
  /// Free day, nothing to do.
  rest,

  /// A search with no results.
  search,

  /// Nothing here yet.
  empty,

  loading,

  /// Something went wrong.
  error,
}

const _files = {
  NexusIllo.rest: 'cat_sleep',
  NexusIllo.search: 'not_found_ghost',
  NexusIllo.empty: 'empty',
  NexusIllo.loading: 'loading_paper_plane',
  NexusIllo.error: 'not_found_ghost',
};

/// The little animation on empty, loading and error screens.
class NexusIllustration extends StatelessWidget {
  final NexusIllo kind;
  final double size;
  const NexusIllustration({super.key, required this.kind, this.size = 140});

  @override
  Widget build(BuildContext context) => RepaintBoundary(
        child: SizedBox(
          width: size,
          height: size,
          child: Lottie.asset(
            'assets/lottie/${_files[kind]}.json',
            animate: !MediaQuery.disableAnimationsOf(context),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          ),
        ),
      );
}
