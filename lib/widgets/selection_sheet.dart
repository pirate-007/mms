import 'package:flutter/material.dart';

Future<(T?,)?> showSelectionSheet<T extends Object>(
  BuildContext context, {
  required String title,
  required T? selected,
  required Map<T, String> options,
  String? allLabel,
}) => showModalBottomSheet<(T?,)>(
  context: context,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) {
    final choices = {null: ?allLabel, ...options};
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final option in choices.entries)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(option.value),
                    selected: option.key == selected,
                    trailing: option.key == selected
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(context, (option.key,)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  },
);
