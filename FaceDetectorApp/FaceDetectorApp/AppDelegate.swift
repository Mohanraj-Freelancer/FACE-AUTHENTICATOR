//
//  AppDelegate.swift
//  FaceDetectorApp
//
//  Created by Mohanraj on 17/11/25.
//

import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    var window: UIWindow?
    var navigationController = UINavigationController()
    var orientationLock = UIInterfaceOrientationMask.all

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let rootViewController = FaceDetectorViewController()
        self.navigationController = UINavigationController(rootViewController: rootViewController)
        self.navigationController.isNavigationBarHidden = true
        self.window = UIWindow(frame: UIScreen.main.bounds)
        self.window?.rootViewController = navigationController
        self.window?.makeKeyAndVisible()
        return true
    }
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {

        if UIDevice.current.userInterfaceIdiom == .pad {
            return .landscape          // iPad → Landscape
        } else {
            return .portrait           // iPhone → Portrait
        }
    }
}

