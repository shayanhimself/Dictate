/// Whether a speech model can be used right now.
enum ModelState: Equatable {
    /// Not in use, because nothing needs it.
    case off
    /// With the part that is downloaded, from 0 to 1, if it is being downloaded.
    case loading(Double?)
    case ready
    case failed(String)
}
