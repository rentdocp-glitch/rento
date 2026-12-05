export default function Loading() {
  return (
    <div className="flex h-full min-h-[200px] w-full items-center justify-center">
      <div className="flex flex-col items-center gap-3 text-gray-400">
        <div className="h-8 w-8 animate-spin rounded-full border-2 border-gray-200 border-t-blue-600" />
        <p className="text-sm">Load ho raha hai...</p>
      </div>
    </div>
  );
}
